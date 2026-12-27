import uuid
from datetime import UTC, datetime, timedelta

from sqlalchemy import event, select

from app.models import DailyStat, EventType, LearningEvent, Streak, User
from app.services.progress import NewEvent, record_events


def _event(type_="srs_review", days_ago=0, **kw):
    return {
        "id": str(uuid.uuid4()),
        "type": type_,
        "occurred_at": (datetime.now(UTC) - timedelta(days=days_ago)).isoformat(),
        **kw,
    }


def test_post_events_updates_xp_daily_stats_and_streak(client, auth_headers, db_session):
    events = [
        _event("srs_review", xp=1, duration_sec=60),
        _event("pronunciation_scored", xp=5, duration_sec=120, score=92, ref_id="你好"),
        _event("lesson_completed", days_ago=1, xp=20, duration_sec=600, score=80, ref_id="hsk1-greetings-01"),
        _event("character_written", days_ago=2, xp=2, score=70, ref_id="好"),
    ]
    res = client.post("/api/events", json={"events": events}, headers=auth_headers)
    assert res.status_code == 200, res.text
    body = res.json()
    assert body["accepted"] == 4 and body["duplicates"] == 0
    assert body["xp_total"] == 28
    assert body["current_streak"] == 3 and body["longest_streak"] == 3

    user = db_session.scalar(select(User))
    stats = {s.stat_date: s for s in db_session.scalars(select(DailyStat).where(DailyStat.user_id == user.id))}
    assert len(stats) == 3
    today = max(stats)
    assert stats[today].reviews_count == 1
    assert stats[today].pronunciation_count == 1
    assert stats[today].minutes_studied == 3
    assert stats[today].xp_earned == 6
    assert stats[today].avg_score == 92


def test_resending_same_ids_is_idempotent(client, auth_headers):
    events = [_event(xp=3), _event(xp=4)]
    first = client.post("/api/events", json={"events": events}, headers=auth_headers).json()
    again = client.post("/api/events", json={"events": events}, headers=auth_headers).json()
    assert first["accepted"] == 2
    assert again["accepted"] == 0 and again["duplicates"] == 2
    assert again["xp_total"] == 7


def test_lesson_completion_xp_is_awarded_once_for_the_first_pass(
    client, auth_headers
):
    lesson_code = "hsk1-greetings-01"
    failed = _event(
        "lesson_completed", xp=20, score=69, ref_id=lesson_code
    )
    failed_response = client.post(
        "/api/events", json={"events": [failed]}, headers=auth_headers
    )
    assert failed_response.status_code == 200, failed_response.text
    assert failed_response.json()["xp_total"] == 0

    first_pass = _event(
        "lesson_completed", xp=0, score=80, ref_id=lesson_code
    )
    first_response = client.post(
        "/api/events", json={"events": [first_pass]}, headers=auth_headers
    )
    assert first_response.status_code == 200, first_response.text
    assert first_response.json()["xp_total"] == 20

    replay = _event(
        "lesson_completed", xp=20, score=95, ref_id=lesson_code
    )
    replay_response = client.post(
        "/api/events", json={"events": [replay]}, headers=auth_headers
    )
    assert replay_response.status_code == 200, replay_response.text
    assert replay_response.json()["xp_total"] == 20

    stored = client.get(
        "/api/events",
        params={"type": "lesson_completed"},
        headers=auth_headers,
    ).json()
    xp_by_id = {event["id"]: event["xp"] for event in stored}
    assert xp_by_id[failed["id"]] == 0
    assert xp_by_id[first_pass["id"]] == 20
    assert xp_by_id[replay["id"]] == 0


def test_streak_breaks_after_a_gap(client, auth_headers, db_session):
    events = [_event(days_ago=d, xp=1) for d in (0, 1, 4, 5, 6, 7)]
    body = client.post("/api/events", json={"events": events}, headers=auth_headers).json()
    assert body["current_streak"] == 2
    assert body["longest_streak"] == 4
    assert db_session.scalar(select(Streak)).current_streak == 2


def test_rejects_unknown_type_future_time_and_missing_token(client, auth_headers):
    bad_type = client.post("/api/events", json={"events": [_event("hack_xp")]}, headers=auth_headers)
    assert bad_type.status_code == 422
    future = _event()
    future["occurred_at"] = (datetime.now(UTC) + timedelta(days=1)).isoformat()
    assert client.post("/api/events", json={"events": [future]}, headers=auth_headers).status_code == 422
    too_much_xp = _event(xp=10_000)
    assert client.post("/api/events", json={"events": [too_much_xp]}, headers=auth_headers).status_code == 422
    assert client.post("/api/events", json={"events": [_event()]}).status_code == 401


def test_list_events_only_returns_my_events(client, auth_headers, register_user):
    client.post("/api/events", json={"events": [_event(xp=1), _event("srs_review", days_ago=3)]}, headers=auth_headers)
    other = register_user(email="khac@chailish.vn")
    client.post(
        "/api/events",
        json={"events": [_event()]},
        headers={"Authorization": f"Bearer {other['access_token']}"},
    )

    mine = client.get("/api/events", headers=auth_headers).json()
    assert len(mine) == 2
    first_page = client.get(
        "/api/events",
        params={"limit": 1, "offset": 0},
        headers=auth_headers,
    ).json()
    second_page = client.get(
        "/api/events",
        params={"limit": 1, "offset": 1},
        headers=auth_headers,
    ).json()
    assert len(first_page) == len(second_page) == 1
    assert first_page[0]["id"] != second_page[0]["id"]
    recent = client.get(
        "/api/events",
        params={"since": (datetime.now(UTC) - timedelta(days=1)).isoformat()},
        headers=auth_headers,
    ).json()
    assert len(recent) == 1
    filtered = client.get("/api/events", params={"type": "pronunciation_scored"}, headers=auth_headers).json()
    assert filtered == []


def test_list_events_can_filter_by_server_sync_time(
    client, auth_headers, db_session
):
    delayed_event = _event(
        days_ago=90, xp=1, ref_id="offline-delayed-event"
    )
    old_server_event = _event(
        days_ago=90, xp=1, ref_id="old-server-event"
    )
    response = client.post(
        "/api/events",
        json={"events": [delayed_event, old_server_event]},
        headers=auth_headers,
    )
    assert response.status_code == 200, response.text

    stored_old_event = db_session.get(
        LearningEvent, uuid.UUID(old_server_event["id"])
    )
    assert stored_old_event is not None
    stored_old_event.synced_at = datetime.now(UTC) - timedelta(days=2)
    db_session.commit()

    since_synced_at = datetime.now(UTC) - timedelta(hours=1)
    events = client.get(
        "/api/events",
        params={"since_synced_at": since_synced_at.isoformat()},
        headers=auth_headers,
    ).json()

    assert [event["id"] for event in events] == [delayed_event["id"]]
    assert "synced_at" in events[0]


def test_keyset_event_pages_do_not_shift_when_new_events_are_inserted(client, auth_headers):
    occurred_at = datetime.now(UTC) - timedelta(days=1)
    original_events = [
        _event(
            "srs_review",
            id=str(uuid.UUID(int=event_id)),
            occurred_at=occurred_at.isoformat(),
            xp=1,
        )
        for event_id in range(1, 5)
    ]
    response = client.post(
        "/api/events",
        json={"events": original_events},
        headers=auth_headers,
    )
    assert response.status_code == 200, response.text

    first_page = client.get(
        "/api/events",
        params={"limit": 2},
        headers=auth_headers,
    ).json()
    assert [event["id"] for event in first_page] == [
        str(uuid.UUID(int=4)),
        str(uuid.UUID(int=3)),
    ]

    inserted = _event(
        "srs_review",
        id=str(uuid.UUID(int=5)),
        occurred_at=occurred_at.isoformat(),
        xp=1,
    )
    response = client.post(
        "/api/events",
        json={"events": [inserted]},
        headers=auth_headers,
    )
    assert response.status_code == 200, response.text

    last = first_page[-1]
    second_page = client.get(
        "/api/events",
        params={
            "limit": 2,
            "before_occurred_at": last["occurred_at"],
            "before_id": last["id"],
        },
        headers=auth_headers,
    ).json()
    assert [event["id"] for event in second_page] == [
        str(uuid.UUID(int=2)),
        str(uuid.UUID(int=1)),
    ]


def test_keyset_cursor_requires_timestamp_and_id_together(client, auth_headers):
    response = client.get(
        "/api/events",
        params={"before_id": str(uuid.uuid4())},
        headers=auth_headers,
    )

    assert response.status_code == 422


def test_user_row_is_locked_before_checking_duplicates(db_session, engine):
    """Hai yêu cầu cùng lúc với chung event_id phải chạy lần lượt (Postgres: SELECT ... FOR UPDATE)."""
    user = User(email="lock@chailish.dev", password_hash="x", full_name="Lock")
    db_session.add(user)
    db_session.commit()
    user.level = "HSK2"  # thay đổi chưa ghi không được mất khi đọc lại dòng users

    statements: list[str] = []

    def collect(_conn, _cursor, statement, *_args):
        statements.append(statement)

    event.listen(engine, "before_cursor_execute", collect)
    try:
        record_events(db_session, user, [NewEvent(type=EventType.STUDY_SESSION, xp=5)])
    finally:
        event.remove(engine, "before_cursor_execute", collect)
    db_session.commit()

    lock = next(i for i, sql in enumerate(statements) if sql.startswith("SELECT users."))
    duplicates = next(i for i, sql in enumerate(statements) if sql.startswith("SELECT learning_events.id"))
    assert lock < duplicates
    assert (user.level, user.xp_total) == ("HSK2", 5)
