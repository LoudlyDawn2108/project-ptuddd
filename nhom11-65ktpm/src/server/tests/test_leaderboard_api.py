"""Kiểm thử API bảng xếp hạng tuần & toàn thời gian: GET /api/leaderboard."""

from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

from app.core.security import create_access_token, hash_password
from app.models import EventType, User, UserStatus
from app.services.progress import NewEvent, record_events

_VN_TZ = ZoneInfo("Asia/Ho_Chi_Minh")


def _create_user(
    db_session,
    *,
    email: str,
    full_name: str,
    display_name: str | None = None,
    avatar_url: str | None = None,
    level: str = "HSK1",
    status: str = UserStatus.ACTIVE,
) -> User:
    user = User(
        email=email,
        password_hash=hash_password("Demo12345"),
        full_name=full_name,
        display_name=display_name,
        avatar_url=avatar_url,
        level=level,
        status=status,
    )
    db_session.add(user)
    db_session.flush()
    return user


def _auth_header_for(user: User) -> dict[str, str]:
    token = create_access_token(user.id)
    return {"Authorization": f"Bearer {token}"}


def test_leaderboard_weekly_ranks_and_excludes_old_events(client, db_session):
    now_vn = datetime.now(_VN_TZ)

    alice = _create_user(
        db_session,
        email="alice-secret@chailish.dev",
        full_name="Alice Nguyễn",
        display_name="Alice",
        avatar_url="preset:panda",
        level="HSK2",
    )
    bob = _create_user(
        db_session,
        email="bob-secret@chailish.dev",
        full_name="Bob Trần",
        display_name=None,
        level="HSK1",
    )
    charlie = _create_user(
        db_session,
        email="charlie-secret@chailish.dev",
        full_name="Charlie Lê",
        display_name="Charlie",
        level="beginner",
    )
    locked = _create_user(
        db_session,
        email="locked@chailish.dev",
        full_name="Locked User",
        display_name="Locked",
        status=UserStatus.LOCKED,
    )

    # Alice: 90 XP trong 7 ngày gần nhất, 500 XP từ 10 ngày trước (ngoài tuần).
    record_events(
        db_session,
        alice,
        [
            NewEvent(type=EventType.QUIZ_COMPLETED, occurred_at=now_vn - timedelta(days=1), xp=50),
            NewEvent(type=EventType.AI_SESSION_FINISHED, occurred_at=now_vn, xp=40),
            NewEvent(type=EventType.QUIZ_COMPLETED, occurred_at=now_vn - timedelta(days=10), xp=500),
        ],
    )
    # Bob: 150 XP trong tuần -> đứng #1 tuần dù xp_total thấp hơn Alice.
    record_events(
        db_session,
        bob,
        [
            NewEvent(type=EventType.QUIZ_COMPLETED, occurred_at=now_vn - timedelta(days=2), xp=100),
            NewEvent(type=EventType.PRONUNCIATION_SCORED, occurred_at=now_vn - timedelta(days=6), xp=50),
        ],
    )
    # Charlie: chỉ học 12 ngày trước -> 0 XP tuần này.
    record_events(
        db_session,
        charlie,
        [
            NewEvent(type=EventType.QUIZ_COMPLETED, occurred_at=now_vn - timedelta(days=12), xp=200),
        ],
    )
    # Tài khoản bị khóa có XP vẫn không được xuất hiện trên bảng xếp hạng.
    record_events(
        db_session,
        locked,
        [
            NewEvent(type=EventType.QUIZ_COMPLETED, occurred_at=now_vn, xp=400),
        ],
    )
    db_session.commit()

    # Khách chưa đăng nhập vẫn xem được Top bảng xếp hạng, my_rank = null, không lộ email.
    guest_res = client.get("/api/leaderboard?period=week")
    assert guest_res.status_code == 200
    guest_body = guest_res.json()
    assert guest_body["period"] == "week"
    assert guest_body["my_rank"] is None
    assert guest_body["my_xp"] is None
    assert len(guest_body["top"]) == 2

    first, second = guest_body["top"]
    assert first["user_id"] == str(bob.id)
    assert first["display_name"] == "Bob Trần"
    assert first["xp"] == 150
    assert first["rank"] == 1
    assert second["user_id"] == str(alice.id)
    assert second["display_name"] == "Alice"
    assert second["avatar_url"] == "preset:panda"
    assert second["level"] == "HSK2"
    assert second["xp"] == 90
    assert second["rank"] == 2

    # Tuyệt đối không lộ email trong payload.
    raw_text = guest_res.text
    for item in guest_body["top"]:
        assert "email" not in item
        assert set(item.keys()) == {"user_id", "display_name", "avatar_url", "level", "xp", "rank"}
    assert "alice-secret@chailish.dev" not in raw_text
    assert "bob-secret@chailish.dev" not in raw_text
    assert "charlie-secret@chailish.dev" not in raw_text

    # Người dùng đăng nhập nhận đúng my_rank và my_xp.
    alice_res = client.get("/api/leaderboard?period=week", headers=_auth_header_for(alice))
    assert alice_res.status_code == 200
    assert alice_res.json()["my_rank"] == 2
    assert alice_res.json()["my_xp"] == 90

    charlie_res = client.get("/api/leaderboard?period=week", headers=_auth_header_for(charlie))
    assert charlie_res.status_code == 200
    assert charlie_res.json()["my_rank"] == 3
    assert charlie_res.json()["my_xp"] == 0

    # Kiểm tra period=all xếp hạng theo xp_total (Alice 590 > Charlie 200 > Bob 150).
    all_res = client.get("/api/leaderboard?period=all", headers=_auth_header_for(charlie))
    assert all_res.status_code == 200
    all_body = all_res.json()
    assert all_body["period"] == "all"
    assert [e["display_name"] for e in all_body["top"]] == ["Alice", "Charlie", "Bob Trần"]
    assert [e["xp"] for e in all_body["top"]] == [590, 200, 150]
    assert all_body["my_rank"] == 2
    assert all_body["my_xp"] == 200


def test_leaderboard_limit_and_my_rank_outside_top(client, db_session):
    now_vn = datetime.now(_VN_TZ)
    users = []
    for i in range(4):
        u = _create_user(
            db_session,
            email=f"ranker-{i}@chailish.dev",
            full_name=f"Học viên {i}",
            display_name=f"Học viên {i}",
        )
        record_events(
            db_session,
            u,
            [NewEvent(type=EventType.QUIZ_COMPLETED, occurred_at=now_vn, xp=(4 - i) * 30)],
        )
        users.append(u)
    db_session.commit()

    res = client.get("/api/leaderboard?period=week&limit=2", headers=_auth_header_for(users[3]))
    assert res.status_code == 200
    body = res.json()
    assert len(body["top"]) == 2
    assert body["top"][0]["rank"] == 1
    assert body["top"][1]["rank"] == 2
    assert body["my_rank"] == 4
    assert body["my_xp"] == 30


def test_leaderboard_rejects_invalid_period(client):
    res = client.get("/api/leaderboard?period=month")
    assert res.status_code == 422
