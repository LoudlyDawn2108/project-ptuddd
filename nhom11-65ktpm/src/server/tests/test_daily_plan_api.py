import uuid
from datetime import UTC, date, datetime, timedelta

from sqlalchemy import select

from app.models import Course, Lesson, PathNode, PathStage, SrsCard, User, Word


def _event(type_: str, days_ago: int = 0, minutes_offset: int = 0, **kw):
    return {
        "id": str(uuid.uuid4()),
        "type": type_,
        "occurred_at": (
            datetime.now(UTC) - timedelta(days=days_ago, minutes=minutes_offset)
        ).isoformat(),
        **kw,
    }


def test_daily_plan_requires_auth(client):
    res = client.get("/api/daily-plan")
    assert res.status_code == 401


def test_daily_plan_empty_for_new_user(client, auth_headers):
    res = client.get("/api/daily-plan", headers=auth_headers)
    assert res.status_code == 200, res.text
    body = res.json()
    assert body["current_streak"] == 0
    assert body["longest_streak"] == 0
    assert body["xp_total"] == 0
    assert body["xp_today"] == 0
    assert body["minutes_today"] == 0
    assert body["daily_goal_minutes"] == 15
    assert body["due_cards_count"] == 0
    assert body["placement_done"] is False
    assert body["next_node"] is None
    assert body["weak_hanzi"] == []


def test_daily_plan_returns_streak_due_cards_next_node_and_weak_hanzi(
    client, db_session, auth_headers
):
    course = Course(code="HSK1", title="HSK 1", order_index=1)
    db_session.add(course)
    db_session.flush()
    lesson1 = Lesson(
        course_id=course.id,
        code="hsk1-dp-01",
        title="Bài 1: Chào hỏi",
        order_index=1,
    )
    lesson2 = Lesson(
        course_id=course.id,
        code="hsk1-dp-02",
        title="Bài 2: Làm quen",
        order_index=2,
    )
    db_session.add_all([lesson1, lesson2])
    db_session.flush()
    w1 = Word(
        lesson_id=lesson1.id,
        code="ni-hao",
        hanzi="你好",
        pinyin="nǐ hǎo",
        meaning_vi="Xin chào",
        order_index=1,
    )
    w2 = Word(
        lesson_id=lesson1.id,
        code="xie-xie",
        hanzi="谢谢",
        pinyin="xiè xie",
        meaning_vi="Cảm ơn",
        order_index=2,
    )
    db_session.add_all([w1, w2])
    stage = PathStage(
        code="hsk1-dp-stage",
        title="HSK 1",
        level="HSK1",
        order_index=1,
        pass_score=70,
    )
    db_session.add(stage)
    db_session.flush()
    node1 = PathNode(
        stage_id=stage.id,
        title=lesson1.title,
        order_index=1,
        node_type="lesson",
        lesson_id=lesson1.id,
        xp_reward=20,
    )
    node2 = PathNode(
        stage_id=stage.id,
        title=lesson2.title,
        order_index=2,
        node_type="lesson",
        lesson_id=lesson2.id,
        xp_reward=20,
    )
    db_session.add_all([node1, node2])
    db_session.flush()

    user = db_session.scalar(select(User).limit(1))
    assert user is not None
    user.daily_goal_minutes = 20
    user.placement_done = True
    today = date.today()
    db_session.add_all(
        [
            # 2 thẻ đến hạn (hôm nay và quá hạn), 1 thẻ tương lai
            SrsCard(user_id=user.id, word_id=w1.id, card_type="hanzi_meaning", due_date=today),
            SrsCard(
                user_id=user.id,
                word_id=w1.id,
                card_type="audio_hanzi",
                due_date=today - timedelta(days=1),
            ),
            SrsCard(
                user_id=user.id,
                word_id=w2.id,
                card_type="hanzi_meaning",
                due_date=today + timedelta(days=3),
            ),
        ]
    )
    db_session.commit()

    # Đẩy sự kiện: hoàn thành bài 1 (85đ -> mở bài 2), học hôm nay 5 phút,
    # chữ '好' viết sai 45đ (mới nhất), chữ '你' ban đầu 50đ nhưng lần sau 92đ (không còn yếu),
    # chữ '口' 62đ.
    events_res = client.post(
        "/api/events",
        headers=auth_headers,
        json={
            "events": [
                _event(
                    "lesson_completed",
                    days_ago=0,
                    minutes_offset=10,
                    xp=20,
                    duration_sec=180,
                    score=85,
                    ref_id="hsk1-dp-01",
                ),
                _event(
                    "character_written",
                    days_ago=0,
                    minutes_offset=8,
                    xp=2,
                    duration_sec=60,
                    score=50,
                    ref_id="你",
                ),
                _event(
                    "character_written",
                    days_ago=0,
                    minutes_offset=6,
                    xp=2,
                    duration_sec=60,
                    score=92,
                    ref_id="你",
                ),
                _event(
                    "character_written",
                    days_ago=0,
                    minutes_offset=4,
                    xp=2,
                    duration_sec=60,
                    score=62,
                    ref_id="口",
                ),
                _event(
                    "character_written",
                    days_ago=0,
                    minutes_offset=2,
                    xp=2,
                    duration_sec=60,
                    score=45,
                    ref_id="好",
                ),
            ]
        },
    )
    assert events_res.status_code == 200, events_res.text

    res = client.get("/api/daily-plan", headers=auth_headers)
    assert res.status_code == 200, res.text
    body = res.json()

    assert body["current_streak"] == 1
    assert body["longest_streak"] == 1
    assert body["xp_total"] == 28
    assert body["xp_today"] == 28
    assert body["minutes_today"] == 7
    assert body["daily_goal_minutes"] == 20
    assert body["due_cards_count"] == 2
    assert body["placement_done"] is True
    assert body["next_node"]["id"] == node2.id
    assert body["next_node"]["title"] == lesson2.title
    assert body["next_node"]["lesson_id"] == lesson2.id
    assert body["next_node"]["stage_level"] == "HSK1"
    assert body["weak_hanzi"] == ["好", "口"]
