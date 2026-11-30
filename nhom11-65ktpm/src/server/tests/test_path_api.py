
import uuid
from datetime import UTC, datetime

from app.models import Course, Lesson, PathNode, PathStage


def _create_path(db_session):
    """Tạo một chặng gồm hai bài học liên tiếp."""
    course = Course(
        code="TEST_HSK1",
        title="HSK 1",
        order_index=1,
    )
    db_session.add(course)
    db_session.flush()

    lesson1 = Lesson(
        course_id=course.id,
        code="test-lesson-01",
        order_index=1,
        title="Bài học 1",
    )
    lesson2 = Lesson(
        course_id=course.id,
        code="test-lesson-02",
        order_index=2,
        title="Bài học 2",
    )
    db_session.add_all([lesson1, lesson2])
    db_session.flush()

    stage = PathStage(
        code="TEST_STAGE",
        order_index=1,
        title="Chặng kiểm thử",
        level="HSK1",
    )
    db_session.add(stage)
    db_session.flush()

    node1 = PathNode(
        stage_id=stage.id,
        lesson_id=lesson1.id,
        order_index=1,
        node_type="lesson",
        title="Bài học 1",
    )
    node2 = PathNode(
        stage_id=stage.id,
        lesson_id=lesson2.id,
        order_index=2,
        node_type="lesson",
        title="Bài học 2",
    )
    db_session.add_all([node1, node2])
    db_session.commit()

    return node1, node2


def test_lesson_completed_unlocks_next_node(
    client, db_session, auth_headers
):
    node1, node2 = _create_path(db_session)

    response = client.post(
        "/api/events",
        headers=auth_headers,
        json={
            "events": [
                {
                    "id": str(uuid.uuid4()),
                    "type": "lesson_completed",
                    "occurred_at": datetime.now(UTC).isoformat(),
                    "score": 80,
                    "ref_id": "test-lesson-01",
                }
            ]
        },
    )

    assert response.status_code == 200, response.text
    assert response.json()["accepted"] == 1

    path_response = client.get("/api/path", headers=auth_headers)

    assert path_response.status_code == 200, path_response.text

    nodes = [
        node
        for stage in path_response.json()["stages"]
        for node in stage["nodes"]
    ]
    nodes_by_id = {node["id"]: node for node in nodes}

    assert nodes_by_id[node1.id]["status"] == "completed"
    assert nodes_by_id[node1.id]["stars"] == 1
    assert nodes_by_id[node2.id]["status"] == "available"


def test_quiz_completed_resolves_lesson_code(client, db_session, auth_headers):
    node1, _ = _create_path(db_session)

    response = client.post(
        "/api/events",
        headers=auth_headers,
        json={
            "events": [
                {
                    "id": str(uuid.uuid4()),
                    "type": "quiz_completed",
                    "occurred_at": datetime.now(UTC).isoformat(),
                    "score": 90,
                    "ref_id": "test-lesson-01",
                }
            ]
        },
    )

    assert response.status_code == 200, response.text
    path_response = client.get("/api/path", headers=auth_headers)
    nodes = [
        node
        for stage in path_response.json()["stages"]
        for node in stage["nodes"]
    ]
    assert next(node for node in nodes if node["id"] == node1.id)["status"] == "completed"


def test_quiz_completed_resolves_both_legacy_node_id_formats(
    client, db_session, auth_headers
):
    node1, node2 = _create_path(db_session)

    response = client.post(
        "/api/events",
        headers=auth_headers,
        json={
            "events": [
                {
                    "id": str(uuid.uuid4()),
                    "type": "quiz_completed",
                    "occurred_at": datetime.now(UTC).isoformat(),
                    "score": 90,
                    "ref_id": ref_id,
                }
                for ref_id in (str(node1.id), f"node-{node2.id}")
            ]
        },
    )

    assert response.status_code == 200, response.text
    assert response.json()["accepted"] == 2
    path_response = client.get("/api/path", headers=auth_headers)
    nodes = [
        node
        for stage in path_response.json()["stages"]
        for node in stage["nodes"]
    ]
    nodes_by_id = {node["id"]: node for node in nodes}
    assert nodes_by_id[node1.id]["status"] == "completed"
    assert nodes_by_id[node2.id]["status"] == "completed"


def test_quiz_completed_does_not_resolve_unknown_lesson_code_by_suffix(
    client, db_session, auth_headers
):
    node1, node2 = _create_path(db_session)

    response = client.post(
        "/api/events",
        headers=auth_headers,
        json={
            "events": [
                {
                    "id": str(uuid.uuid4()),
                    "type": "quiz_completed",
                    "occurred_at": datetime.now(UTC).isoformat(),
                    "score": 90,
                    "ref_id": f"hsk1-old-{node2.id:02d}",
                }
            ]
        },
    )

    assert response.status_code == 200, response.text
    path_response = client.get("/api/path", headers=auth_headers)
    nodes = [
        node
        for stage in path_response.json()["stages"]
        for node in stage["nodes"]
    ]
    nodes_by_id = {node["id"]: node for node in nodes}
    assert nodes_by_id[node1.id]["status"] == "available"
    assert nodes_by_id[node2.id]["status"] == "locked"
    assert nodes_by_id[node2.id]["best_score"] is None


def test_complete_locked_node_returns_409(
    client, db_session, auth_headers
):
    node1, node2 = _create_path(db_session)

    # Chuyển node thứ hai thành node kiểm tra, không gắn với bài học.
    node2.lesson_id = None
    node2.node_type = "quiz"
    db_session.commit()

    response = client.post(
        f"/api/path/nodes/{node2.id}/complete",
        headers=auth_headers,
        json={"score": 80},
    )

    assert response.status_code == 409


def test_complete_lesson_node_returns_400(
    client, db_session, auth_headers
):
    node1, node2 = _create_path(db_session)

    response = client.post(
        f"/api/path/nodes/{node1.id}/complete",
        headers=auth_headers,
        json={"score": 80},
    )

    assert response.status_code == 400


def _create_two_stage_path(db_session):
    """Tạo 2 chặng: chặng 1 (1 bài + stage_test) và chặng 2 (1 bài)."""
    c1 = Course(code="HSK1_T", title="HSK 1", order_index=1)
    c2 = Course(code="HSK2_T", title="HSK 2", order_index=2)
    db_session.add_all([c1, c2])
    db_session.flush()

    l1 = Lesson(course_id=c1.id, code="t-hsk1-01", order_index=1, title="HSK1 Bài 1")
    l2 = Lesson(course_id=c2.id, code="t-hsk2-01", order_index=1, title="HSK2 Bài 1")
    db_session.add_all([l1, l2])
    db_session.flush()

    s1 = PathStage(code="stage-1", order_index=1, title="HSK 1", level="HSK1")
    s2 = PathStage(code="stage-2", order_index=2, title="HSK 2", level="HSK2")
    db_session.add_all([s1, s2])
    db_session.flush()

    n1 = PathNode(stage_id=s1.id, lesson_id=l1.id, order_index=1, node_type="lesson", title="HSK1 Bài 1")
    n_test = PathNode(
        stage_id=s1.id,
        lesson_id=None,
        order_index=2,
        node_type="stage_test",
        title="Kiểm tra cuối chặng",
        xp_reward=50,
    )
    n2 = PathNode(stage_id=s2.id, lesson_id=l2.id, order_index=1, node_type="lesson", title="HSK2 Bài 1")
    db_session.add_all([n1, n_test, n2])
    db_session.commit()
    return n1, n_test, n2


def test_get_path_requires_auth(client):
    response = client.get("/api/path")
    assert response.status_code == 401


def test_complete_stage_test_unlocks_next_stage_and_awards_xp_once(
    client, db_session, auth_headers
):
    n1, n_test, n2 = _create_two_stage_path(db_session)

    # Hoàn thành bài 1 để mở khóa stage_test.
    ev_res = client.post(
        "/api/events",
        headers=auth_headers,
        json={
            "events": [
                {
                    "id": str(uuid.uuid4()),
                    "type": "lesson_completed",
                    "occurred_at": datetime.now(UTC).isoformat(),
                    "score": 85,
                    "ref_id": "t-hsk1-01",
                }
            ]
        },
    )
    assert ev_res.status_code == 200, ev_res.text

    # Trượt stage_test (< 70): chưa hoàn thành, chặng 2 vẫn khóa, 0 XP.
    fail_res = client.post(
        f"/api/path/nodes/{n_test.id}/complete",
        headers=auth_headers,
        json={"score": 55},
    )
    assert fail_res.status_code == 200, fail_res.text
    fail_body = fail_res.json()
    assert fail_body["next_node_id"] == n_test.id
    assert fail_body["completed_nodes"] == 1
    assert fail_body["stages"][0]["nodes"][1]["status"] == "available"
    assert fail_body["stages"][0]["nodes"][1]["attempts_count"] == 1
    assert fail_body["stages"][1]["nodes"][0]["status"] == "locked"

    # Đạt stage_test (>= 70): hoàn thành chặng 1, mở khóa bài đầu chặng 2.
    pass_res = client.post(
        f"/api/path/nodes/{n_test.id}/complete",
        headers=auth_headers,
        json={"score": 90},
    )
    assert pass_res.status_code == 200, pass_res.text
    pass_body = pass_res.json()
    assert pass_body["total_nodes"] == 3
    assert pass_body["completed_nodes"] == 2
    assert pass_body["next_node_id"] == n2.id
    assert pass_body["stages"][0]["nodes"][1]["status"] == "completed"
    assert pass_body["stages"][0]["nodes"][1]["stars"] == 2
    assert pass_body["stages"][0]["nodes"][1]["best_score"] == 90.0
    assert pass_body["stages"][1]["nodes"][0]["status"] == "available"

    me_after_first = client.get("/api/me", headers=auth_headers)
    assert me_after_first.status_code == 200
    xp_after_first = me_after_first.json()["xp_total"]
    # lesson_completed on n1 (+20 XP) + first pass of stage_test n_test (+50 XP)
    assert xp_after_first == 70

    # Làm lại đạt điểm cao hơn: cập nhật best_score nhưng không cộng XP lần 2.
    retry_res = client.post(
        f"/api/path/nodes/{n_test.id}/complete",
        headers=auth_headers,
        json={"score": 98},
    )
    assert retry_res.status_code == 200
    assert retry_res.json()["stages"][0]["nodes"][1]["stars"] == 3
    me_after_retry = client.get("/api/me", headers=auth_headers)
    assert me_after_retry.json()["xp_total"] == xp_after_first


def test_complete_unknown_node_returns_404(client, auth_headers):
    response = client.post(
        "/api/path/nodes/999999/complete",
        headers=auth_headers,
        json={"score": 90},
    )
    assert response.status_code == 404
