import json
import uuid
from pathlib import Path

from sqlalchemy import select

from app.models import (
    Course,
    EventType,
    LearningEvent,
    Lesson,
    PathNode,
    PathStage,
    User,
    UserPathProgress,
)


def _load_placement_questions() -> list[dict]:
    path = Path(__file__).resolve().parents[3] / "data" / "quizzes" / "placement.json"
    return json.loads(path.read_text(encoding="utf-8"))["questions"]


def _seed_full_path(db_session):
    """Tạo lộ trình gồm 5 bài HSK1 + 1 kiểm tra cuối chặng HSK1 + 2 bài HSK2."""
    c1 = Course(code="HSK1", title="HSK 1", order_index=1)
    c2 = Course(code="HSK2", title="HSK 2", order_index=2)
    db_session.add_all([c1, c2])
    db_session.flush()

    hsk1_lessons = [
        Lesson(course_id=c1.id, code=f"hsk1-l{i:02d}", order_index=i, title=f"HSK1 Bài {i}")
        for i in range(1, 6)
    ]
    hsk2_lessons = [
        Lesson(course_id=c2.id, code=f"hsk2-l{i:02d}", order_index=i, title=f"HSK2 Bài {i}")
        for i in range(1, 3)
    ]
    db_session.add_all([*hsk1_lessons, *hsk2_lessons])
    db_session.flush()

    s1 = PathStage(code="hsk1-stage-1", order_index=1, title="HSK 1", level="HSK1")
    s2 = PathStage(code="hsk2-stage-1", order_index=2, title="HSK 2", level="HSK2")
    db_session.add_all([s1, s2])
    db_session.flush()

    hsk1_nodes = [
        PathNode(
            stage_id=s1.id,
            lesson_id=lesson.id,
            order_index=idx,
            node_type="lesson",
            title=lesson.title,
        )
        for idx, lesson in enumerate(hsk1_lessons, start=1)
    ]
    stage_test = PathNode(
        stage_id=s1.id,
        lesson_id=None,
        order_index=6,
        node_type="stage_test",
        title="Kiểm tra cuối chặng HSK 1",
    )
    hsk2_nodes = [
        PathNode(
            stage_id=s2.id,
            lesson_id=lesson.id,
            order_index=idx,
            node_type="lesson",
            title=lesson.title,
        )
        for idx, lesson in enumerate(hsk2_lessons, start=1)
    ]
    db_session.add_all([*hsk1_nodes, stage_test, *hsk2_nodes])
    db_session.commit()
    return hsk1_nodes, stage_test, hsk2_nodes


def test_placement_requires_auth(client):
    res = client.post("/api/placement-test", json={"score": 80})
    assert res.status_code == 401


def test_placement_validation_errors(client, auth_headers):
    assert client.post("/api/placement-test", headers=auth_headers, json={}).status_code == 422
    assert (
        client.post(
            "/api/placement-test",
            headers=auth_headers,
            json={"answers": [{"question_id": "unknown-id", "selected_index": 0}]},
        ).status_code
        == 422
    )
    questions = _load_placement_questions()
    dup_id = questions[0]["id"]
    assert (
        client.post(
            "/api/placement-test",
            headers=auth_headers,
            json={
                "answers": [
                    {"question_id": dup_id, "selected_index": 0},
                    {"question_id": dup_id, "selected_index": 0},
                ]
            },
        ).status_code
        == 422
    )
    assert (
        client.post(
            "/api/placement-test",
            headers=auth_headers,
            json={
                "breakdown": {
                    "pinyin_correct": 6,
                    "pinyin_total": 5,
                    "hsk1_correct": 2,
                    "hsk1_total": 5,
                    "hsk2_correct": 0,
                    "hsk2_total": 5,
                }
            },
        ).status_code
        == 422
    )


def test_placement_answers_beginner(client, db_session, auth_headers):
    hsk1_nodes, _, _ = _seed_full_path(db_session)
    questions = _load_placement_questions()

    # Chỉ trả lời đúng 2 câu Pinyin -> beginner
    answers = [
        {
            "question_id": q["id"],
            "selected_index": q["correctIndex"]
            if i < 2
            else (q["correctIndex"] + 1) % len(q["options"]),
        }
        for i, q in enumerate(questions)
    ]

    res = client.post(
        "/api/placement-test",
        headers=auth_headers,
        json={"answers": answers, "duration_sec": 95},
    )
    assert res.status_code == 200, res.text
    data = res.json()
    assert data["assigned_level"] == "beginner"
    assert data["correct_count"] == 2
    assert data["total_questions"] == 15
    assert data["placement_done"] is True
    assert data["unlocked_count"] == 1
    assert data["starting_node"]["id"] == hsk1_nodes[0].id

    me = client.get("/api/me", headers=auth_headers).json()
    assert me["level"] == "beginner"
    assert me["placement_done"] is True

    path = client.get("/api/path", headers=auth_headers).json()
    stage1_nodes = path["stages"][0]["nodes"]
    assert stage1_nodes[0]["status"] == "available"
    assert stage1_nodes[1]["status"] == "locked"


def test_placement_answers_hsk1_unlocks_first_three_nodes(
    client, db_session, auth_headers
):
    hsk1_nodes, _, _ = _seed_full_path(db_session)
    questions = _load_placement_questions()

    # Đúng 4 Pinyin, 4 HSK1, 1 HSK2 -> 9/15 -> HSK1
    answers = []
    counts = {"PINYIN": 0, "HSK1": 0, "HSK2": 0}
    targets = {"PINYIN": 4, "HSK1": 4, "HSK2": 1}
    for q in questions:
        lvl = q["level"]
        is_right = counts[lvl] < targets[lvl]
        if is_right:
            counts[lvl] += 1
        answers.append(
            {
                "question_id": q["id"],
                "selected_index": q["correctIndex"]
                if is_right
                else (q["correctIndex"] + 1) % len(q["options"]),
            }
        )

    event_id = str(uuid.uuid4())
    res = client.post(
        "/api/placement-test",
        headers=auth_headers,
        json={"answers": answers, "duration_sec": 120, "event_id": event_id},
    )
    assert res.status_code == 200, res.text
    data = res.json()
    assert data["assigned_level"] == "HSK1"
    assert data["correct_count"] == 9
    assert data["score"] == 60.0
    assert data["unlocked_count"] == 4
    assert data["starting_node"]["id"] == hsk1_nodes[3].id

    path = client.get("/api/path", headers=auth_headers).json()
    stage1_nodes = path["stages"][0]["nodes"]
    assert [n["status"] for n in stage1_nodes[:4]] == [
        "completed",
        "completed",
        "completed",
        "available",
    ]
    assert path["next_node_id"] == hsk1_nodes[3].id

    # Sự kiện placement_completed được ghi và không bị nhân đôi khi outbox gửi lại cùng id
    ev = db_session.scalar(
        select(LearningEvent).where(LearningEvent.type == EventType.PLACEMENT_COMPLETED)
    )
    assert ev is not None
    assert str(ev.id) == event_id
    assert ev.xp == 0
    assert ev.data["level"] == "HSK1"

    dup_res = client.post(
        "/api/events",
        headers=auth_headers,
        json={
            "events": [
                {
                    "id": event_id,
                    "type": "placement_completed",
                    "occurred_at": ev.occurred_at.isoformat(),
                    "xp": 0,
                    "score": 60.0,
                    "data": {"level": "HSK1"},
                }
            ]
        },
    )
    assert dup_res.status_code == 200
    assert dup_res.json()["duplicates"] == 1


def test_placement_answers_hsk2_jumps_to_hsk2_stage(client, db_session, auth_headers):
    hsk1_nodes, stage_test, hsk2_nodes = _seed_full_path(db_session)
    questions = _load_placement_questions()

    answers = [
        {"question_id": q["id"], "selected_index": q["correctIndex"]}
        for q in questions
    ]

    res = client.post(
        "/api/placement-test",
        headers=auth_headers,
        json={"answers": answers, "duration_sec": 150},
    )
    assert res.status_code == 200, res.text
    data = res.json()
    assert data["assigned_level"] == "HSK2"
    assert data["score"] == 100.0
    assert data["unlocked_count"] == len(hsk1_nodes) + 2  # 5 HSK1 + stage_test + 1 HSK2
    assert data["starting_node"]["id"] == hsk2_nodes[0].id
    assert data["starting_node"]["stage_level"] == "HSK2"

    path = client.get("/api/path", headers=auth_headers).json()
    hsk1_statuses = [n["status"] for n in path["stages"][0]["nodes"]]
    assert all(s == "completed" for s in hsk1_statuses)
    hsk2_statuses = [n["status"] for n in path["stages"][1]["nodes"]]
    assert hsk2_statuses == ["available", "locked"]
    assert path["next_node_id"] == hsk2_nodes[0].id


def test_placement_breakdown_and_score_only_and_preserves_existing_score(
    client, db_session, auth_headers
):
    hsk1_nodes, _, _ = _seed_full_path(db_session)
    user = db_session.scalar(select(User))
    db_session.add(
        UserPathProgress(
            user_id=user.id,
            node_id=hsk1_nodes[0].id,
            status="completed",
            best_score=96.0,
            stars=3,
            attempts_count=1,
        )
    )
    db_session.commit()

    # Breakdown -> HSK1
    res = client.post(
        "/api/placement-test",
        headers=auth_headers,
        json={
            "breakdown": {
                "pinyin_correct": 4,
                "pinyin_total": 5,
                "hsk1_correct": 3,
                "hsk1_total": 5,
                "hsk2_correct": 1,
                "hsk2_total": 5,
            }
        },
    )
    assert res.status_code == 200
    assert res.json()["assigned_level"] == "HSK1"

    # Điểm 96 ở node 1 phải được giữ nguyên, không bị hạ xuống 70
    db_session.expire_all()
    row = db_session.scalar(
        select(UserPathProgress).where(
            UserPathProgress.user_id == user.id,
            UserPathProgress.node_id == hsk1_nodes[0].id,
        )
    )
    assert row.best_score == 96.0
    assert row.stars == 3

    # Score-only -> HSK2
    score_res = client.post(
        "/api/placement-test",
        headers=auth_headers,
        json={"score": 82.0},
    )
    assert score_res.status_code == 200
    assert score_res.json()["assigned_level"] == "HSK2"
    assert score_res.json()["score"] == 82.0
