import uuid
from datetime import UTC, date, datetime, timedelta

from sqlalchemy import select

from app.models import Attempt, Course, Lesson, SrsCard, Word, WritingAttempt


def _seed_word(db_session, *, lesson_code="hsk1-greetings-01", word_code="ni-hao") -> Word:
    course = db_session.scalar(select(Course).where(Course.code == "HSK1"))
    if course is None:
        course = Course(code="HSK1", title="HSK 1", order_index=1)
        db_session.add(course)
        db_session.flush()

    lesson = db_session.scalar(select(Lesson).where(Lesson.code == lesson_code))
    if lesson is None:
        lesson = Lesson(
            course_id=course.id,
            code=lesson_code,
            order_index=1,
            title="Chào hỏi cơ bản",
        )
        db_session.add(lesson)
        db_session.flush()

    word = db_session.scalar(
        select(Word).where(Word.lesson_id == lesson.id, Word.code == word_code)
    )
    if word is None:
        word = Word(
            lesson_id=lesson.id,
            code=word_code,
            order_index=1,
            hanzi="你好",
            pinyin="nǐ hǎo",
            han_viet="nhĩ hảo",
            meaning_vi="xin chào",
            example={"hanzi": "你好！", "pinyin": "Nǐ hǎo!", "meaningVi": "Xin chào!"},
        )
        db_session.add(word)
        db_session.flush()
    db_session.commit()
    return word


def test_sync_push_is_idempotent_for_all_supported_kinds(client, auth_headers, db_session):
    word = _seed_word(db_session)
    srs_id = str(uuid.uuid4())
    writing_id = str(uuid.uuid4())
    pron_id = str(uuid.uuid4())
    now = datetime.now(UTC)

    items = [
        {
            "id": srs_id,
            "kind": "srs_card",
            "payload": {
                "word_key": "hsk1-greetings-01/ni-hao",
                "card_type": "hanzi_meaning",
                "ease_factor": 2.5,
                "interval_days": 1,
                "repetitions": 1,
                "lapses": 0,
                "due_date": date.today().isoformat(),
                "last_reviewed_at": now.isoformat(),
                "updated_at": now.isoformat(),
            },
        },
        {
            "id": writing_id,
            "kind": "writing_attempt",
            "payload": {
                "hanzi": "好",
                "mode": "free",
                "wrong_strokes": 1,
                "hints_used": 0,
                "score": 88.5,
                "duration_ms": 2400,
                "stroke_errors": [{"stroke": 2, "error": "wrong_direction"}],
            },
        },
        {
            "id": pron_id,
            "kind": "pronunciation_attempt",
            "payload": {
                "word_key": "hsk1-greetings-01/ni-hao",
                "reference_text": "你好",
                "reference_pinyin": "nǐ hǎo",
                "recognized_text": "你好",
                "mode": "offline",
                "overall_score": 91.0,
                "accuracy_score": 90.0,
                "tone_score": 92.0,
                "duration_ms": 1500,
            },
        },
    ]

    first = client.post("/api/sync/push", json={"items": items}, headers=auth_headers)
    assert first.status_code == 200, first.text
    first_body = first.json()
    assert first_body["accepted"] == 3
    assert first_body["updated"] == 0

    again = client.post("/api/sync/push", json={"items": items}, headers=auth_headers)
    assert again.status_code == 200, again.text
    again_body = again.json()
    assert again_body["accepted"] == 0
    assert again_body["updated"] == 3

    assert len(db_session.scalars(select(SrsCard)).all()) == 1
    assert len(db_session.scalars(select(WritingAttempt)).all()) == 1
    assert len(db_session.scalars(select(Attempt)).all()) == 1

    stored_card = db_session.scalar(select(SrsCard))
    assert stored_card.word_id == word.id


def test_sync_push_srs_card_upserts_by_unique_key_without_duplicate(
    client, auth_headers, db_session
):
    _seed_word(db_session, lesson_code="hsk1-greetings-01", word_code="xiexie")
    t1 = datetime.now(UTC)
    t2 = t1 + timedelta(minutes=5)

    first = client.post(
        "/api/sync/push",
        json={
            "items": [
                {
                    "id": str(uuid.uuid4()),
                    "kind": "srs_card",
                    "payload": {
                        "lesson_code": "hsk1-greetings-01",
                        "word_code": "xiexie",
                        "card_type": "audio_hanzi",
                        "ease_factor": 2.5,
                        "interval_days": 1,
                        "repetitions": 1,
                        "lapses": 0,
                        "due_date": "2026-12-01",
                        "updated_at": t1.isoformat(),
                    },
                }
            ]
        },
        headers=auth_headers,
    )
    assert first.status_code == 200, first.text
    assert first.json()["accepted"] == 1

    second = client.post(
        "/api/sync/push",
        json={
            "items": [
                {
                    "id": str(uuid.uuid4()),
                    "kind": "srs_card",
                    "payload": {
                        "lesson_code": "hsk1-greetings-01",
                        "word_code": "xiexie",
                        "card_type": "audio_hanzi",
                        "ease_factor": 2.6,
                        "interval_days": 6,
                        "repetitions": 2,
                        "lapses": 0,
                        "due_date": "2026-12-07",
                        "updated_at": t2.isoformat(),
                    },
                }
            ]
        },
        headers=auth_headers,
    )
    assert second.status_code == 200, second.text
    assert second.json()["accepted"] == 0
    assert second.json()["updated"] == 1

    cards = db_session.scalars(select(SrsCard)).all()
    assert len(cards) == 1
    assert cards[0].repetitions == 2
    assert cards[0].interval_days == 6


def test_sync_push_rejects_unknown_kind_and_invalid_payload(client, auth_headers, db_session):
    _seed_word(db_session)

    bad_kind = client.post(
        "/api/sync/push",
        json={
            "items": [
                {
                    "id": str(uuid.uuid4()),
                    "kind": "unknown_kind",
                    "payload": {"foo": "bar"},
                }
            ]
        },
        headers=auth_headers,
    )
    assert bad_kind.status_code == 422

    missing_fields = client.post(
        "/api/sync/push",
        json={
            "items": [
                {
                    "id": str(uuid.uuid4()),
                    "kind": "writing_attempt",
                    "payload": {"hanzi": "好"},
                }
            ]
        },
        headers=auth_headers,
    )
    assert missing_fields.status_code == 422

    missing_word = client.post(
        "/api/sync/push",
        json={
            "items": [
                {
                    "id": str(uuid.uuid4()),
                    "kind": "srs_card",
                    "payload": {
                        "word_key": "hsk1-greetings-01/does-not-exist",
                        "card_type": "hanzi_meaning",
                        "due_date": "2026-12-01",
                    },
                }
            ]
        },
        headers=auth_headers,
    )
    assert missing_word.status_code == 422

    unauth = client.post(
        "/api/sync/push",
        json={
            "items": [
                {
                    "id": str(uuid.uuid4()),
                    "kind": "writing_attempt",
                    "payload": {"hanzi": "好", "mode": "free", "score": 90},
                }
            ]
        },
    )
    assert unauth.status_code == 401


def test_sync_pull_returns_only_current_user_data_and_supports_since(
    client, auth_headers, register_user, db_session
):
    _seed_word(db_session)
    now = datetime.now(UTC)

    srs_id = str(uuid.uuid4())
    writing_id = str(uuid.uuid4())
    event_id = str(uuid.uuid4())

    push_res = client.post(
        "/api/sync/push",
        json={
            "items": [
                {
                    "id": srs_id,
                    "kind": "srs_card",
                    "payload": {
                        "word_key": "hsk1-greetings-01/ni-hao",
                        "card_type": "hanzi_meaning",
                        "ease_factor": 2.5,
                        "interval_days": 1,
                        "repetitions": 1,
                        "lapses": 0,
                        "due_date": "2026-12-01",
                        "updated_at": now.isoformat(),
                    },
                },
                {
                    "id": writing_id,
                    "kind": "writing_attempt",
                    "payload": {
                        "hanzi": "你",
                        "mode": "trace",
                        "wrong_strokes": 0,
                        "hints_used": 1,
                        "score": 95.0,
                        "duration_ms": 1800,
                    },
                },
            ]
        },
        headers=auth_headers,
    )
    assert push_res.status_code == 200, push_res.text

    ev_res = client.post(
        "/api/events",
        json={
            "events": [
                {
                    "id": event_id,
                    "type": "character_written",
                    "occurred_at": now.isoformat(),
                    "xp": 2,
                    "duration_sec": 30,
                    "score": 95.0,
                    "ref_id": "你",
                }
            ]
        },
        headers=auth_headers,
    )
    assert ev_res.status_code == 200, ev_res.text

    other = register_user(email="khac@chailish.vn")
    other_headers = {"Authorization": f"Bearer {other['access_token']}"}
    client.post(
        "/api/sync/push",
        json={
            "items": [
                {
                    "id": str(uuid.uuid4()),
                    "kind": "writing_attempt",
                    "payload": {"hanzi": "口", "mode": "free", "score": 80.0},
                }
            ]
        },
        headers=other_headers,
    )

    pull_res = client.get("/api/sync/pull", headers=auth_headers)
    assert pull_res.status_code == 200, pull_res.text
    body = pull_res.json()

    assert body["xp_total"] == 2
    assert body["user"]["xp_total"] == 2
    assert body["streak"]["current_streak"] == 1
    assert body["streak"]["longest_streak"] == 1
    assert [c["id"] for c in body["srs_cards"]] == [srs_id]
    assert body["srs_cards"][0]["word"]["hanzi"] == "你好"
    assert [w["id"] for w in body["writing_attempts"]] == [writing_id]
    assert [e["id"] for e in body["events"]] == [event_id]

    future_since = (datetime.now(UTC) + timedelta(hours=1)).isoformat()
    filtered = client.get(
        "/api/sync/pull",
        params={"since": future_since},
        headers=auth_headers,
    )
    assert filtered.status_code == 200, filtered.text
    filtered_body = filtered.json()
    assert filtered_body["srs_cards"] == []
    assert filtered_body["writing_attempts"] == []
    assert filtered_body["events"] == []
    assert filtered_body["xp_total"] == 2

    assert client.get("/api/sync/pull").status_code == 401
