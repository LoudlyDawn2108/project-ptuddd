import uuid
from datetime import UTC, datetime, timedelta
from zoneinfo import ZoneInfo

from sqlalchemy import select

from app.models import Streak, User


def _event(type_="srs_review", days_ago=0, **kw):
    return {
        "id": str(uuid.uuid4()),
        "type": type_,
        "occurred_at": (datetime.now(UTC) - timedelta(days=days_ago)).isoformat(),
        **kw,
    }


def test_statistics_requires_auth(client):
    res = client.get("/api/me/statistics")
    assert res.status_code == 401


def test_statistics_empty_for_new_user(client, auth_headers):
    res = client.get("/api/me/statistics", headers=auth_headers)
    assert res.status_code == 200, res.text
    body = res.json()
    assert len(body["weekly_minutes"]) == 7
    assert len(body["heatmap_days"]) == 84
    assert all(day["minutes"] == 0 and day["xp"] == 0 for day in body["weekly_minutes"])
    assert all(day["minutes"] == 0 and day["xp"] == 0 for day in body["heatmap_days"])
    assert body["tone_accuracy"] == {"1": 0.0, "2": 0.0, "3": 0.0, "4": 0.0}
    assert body["mastered_hanzi_count"] == 0
    assert body["learned_words_count"] == 0
    assert body["total_minutes"] == 0
    assert body["current_streak"] == 0
    assert body["longest_streak"] == 0
    assert body["xp_total"] == 0


def test_statistics_aggregates_events_and_daily_stats(client, auth_headers):
    events = [
        # Today: 2 minutes (120s), 6 XP
        _event("srs_review", days_ago=0, xp=1, duration_sec=60, ref_id="hsk1/ni-hao", data={"quality": 4}),
        _event("srs_review", days_ago=0, xp=1, duration_sec=0, ref_id="hsk1/ni-hao", data={"quality": 5}),
        _event("srs_review", days_ago=0, xp=1, duration_sec=0, ref_id="hsk1/xie-xie", data={"quality": 3}),
        _event("srs_review", days_ago=0, xp=1, duration_sec=0, ref_id="hsk1/zai-jian", data={"quality": 5}),
        _event(
            "pronunciation_scored",
            days_ago=0,
            xp=2,
            duration_sec=60,
            score=85,
            ref_id="你好",
            data={"tones": {"1": 80, "2": 60, "3": 90}},
        ),
        # Yesterday: 3 minutes (180s), 7 XP
        _event(
            "pronunciation_scored",
            days_ago=1,
            xp=5,
            duration_sec=120,
            score=92,
            ref_id="谢谢",
            data={"tones": {"1": 90, "2": 80}},
        ),
        _event("character_written", days_ago=1, xp=2, duration_sec=60, score=80, ref_id="好"),
        # 10 days ago (outside 7d weekly, inside 84d heatmap): 5 minutes (300s), 4 XP
        _event("character_written", days_ago=10, xp=2, duration_sec=180, score=95, ref_id="好"),
        _event("character_written", days_ago=10, xp=2, duration_sec=120, score=79, ref_id="人"),
        # 90 days ago (outside 84d heatmap, still counts in total_minutes & mastered): 4 minutes (240s), 2 XP
        _event("character_written", days_ago=90, xp=2, duration_sec=240, score=88, ref_id="学"),
    ]
    post_res = client.post("/api/events", json={"events": events}, headers=auth_headers)
    assert post_res.status_code == 200, post_res.text

    res = client.get("/api/me/statistics", headers=auth_headers)
    assert res.status_code == 200, res.text
    body = res.json()

    assert len(body["weekly_minutes"]) == 7
    assert len(body["heatmap_days"]) == 84
    assert body["weekly_minutes"][-1]["minutes"] == 2
    assert body["weekly_minutes"][-1]["xp"] == 6
    assert body["weekly_minutes"][-2]["minutes"] == 3
    assert body["weekly_minutes"][-2]["xp"] == 7
    assert sum(d["minutes"] for d in body["weekly_minutes"]) == 5

    # Heatmap covers last 84 days -> today (2) + yesterday (3) + 10 days ago (5) = 10
    assert sum(d["minutes"] for d in body["heatmap_days"]) == 10
    assert body["total_minutes"] == 14

    # Distinct hanzi >= 80: "好", "学" ("人" scored 79)
    assert body["mastered_hanzi_count"] == 2
    # Distinct srs_review quality >= 4: "hsk1/ni-hao", "hsk1/zai-jian" ("xie-xie" quality 3)
    assert body["learned_words_count"] == 2

    # Tone accuracy: 1 -> (80+90)/2=85.0, 2 -> (60+80)/2=70.0, 3 -> 90.0, 4 -> 0.0
    assert body["tone_accuracy"] == {"1": 85.0, "2": 70.0, "3": 90.0, "4": 0.0}
    assert body["current_streak"] == 2
    assert body["longest_streak"] == 2
    assert body["xp_total"] == 19


def test_statistics_isolated_per_user_and_handles_stale_streak(
    client, auth_headers, register_user, db_session
):
    client.post(
        "/api/events",
        json={
            "events": [
                _event("character_written", days_ago=0, xp=2, duration_sec=60, score=90, ref_id="你"),
            ]
        },
        headers=auth_headers,
    )

    other = register_user(email="other_stats@chailish.vn")
    client.post(
        "/api/events",
        json={
            "events": [
                _event("character_written", days_ago=0, xp=2, duration_sec=300, score=95, ref_id="我"),
                _event("srs_review", days_ago=0, xp=1, duration_sec=60, ref_id="hsk1/wo", data={"quality": 5}),
            ]
        },
        headers={"Authorization": f"Bearer {other['access_token']}"},
    )

    # Simulate stale streak on the first user (last_active_date older than yesterday)
    user = db_session.scalar(select(User).where(User.email == "hoc@chailish.vn"))
    streak = db_session.get(Streak, user.id)
    assert streak is not None
    today_local = datetime.now(ZoneInfo(user.timezone)).date()
    streak.last_active_date = today_local - timedelta(days=4)
    streak.current_streak = 3
    streak.longest_streak = 5
    db_session.commit()

    res = client.get("/api/me/statistics", headers=auth_headers)
    assert res.status_code == 200, res.text
    body = res.json()
    assert body["mastered_hanzi_count"] == 1
    assert body["learned_words_count"] == 0
    assert body["total_minutes"] == 1
    assert body["current_streak"] == 0
    assert body["longest_streak"] == 5
