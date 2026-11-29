"""Kiểm thử API hồ sơ cá nhân: GET /api/me và PATCH /api/me."""

import pytest


def test_patch_me_requires_auth(client):
    res = client.patch("/api/me", json={"full_name": "Tên Mới"})
    assert res.status_code == 401
    assert res.headers["WWW-Authenticate"] == "Bearer"


def test_get_me_includes_reminder_time_null_by_default(client, auth_headers):
    res = client.get("/api/me", headers=auth_headers)
    assert res.status_code == 200
    data = res.json()
    assert "reminder_time" in data
    assert data["reminder_time"] is None


def test_patch_me_updates_all_allowed_fields(client, auth_headers):
    res = client.patch(
        "/api/me",
        headers=auth_headers,
        json={
            "full_name": "  Nguyễn Văn Đệ  ",
            "display_name": "  Tiểu Đệ  ",
            "avatar_url": "preset:panda",
            "daily_goal_minutes": 45,
            "reminder_time": "20:30",
        },
    )
    assert res.status_code == 200
    data = res.json()
    assert data["full_name"] == "Nguyễn Văn Đệ"
    assert data["display_name"] == "Tiểu Đệ"
    assert data["avatar_url"] == "preset:panda"
    assert data["daily_goal_minutes"] == 45
    assert data["reminder_time"] == "20:30"

    # Kiểm tra đã lưu vào CSDL qua GET /api/me.
    fetched = client.get("/api/me", headers=auth_headers).json()
    assert fetched["full_name"] == "Nguyễn Văn Đệ"
    assert fetched["display_name"] == "Tiểu Đệ"
    assert fetched["avatar_url"] == "preset:panda"
    assert fetched["daily_goal_minutes"] == 45
    assert fetched["reminder_time"] == "20:30"


def test_patch_me_partial_update_preserves_other_fields(client, auth_headers):
    client.patch(
        "/api/me",
        headers=auth_headers,
        json={
            "full_name": "Tên Ban Đầu",
            "display_name": "Biệt Danh",
            "daily_goal_minutes": 30,
            "reminder_time": "07:15",
        },
    )
    res = client.patch(
        "/api/me",
        headers=auth_headers,
        json={"daily_goal_minutes": 60},
    )
    assert res.status_code == 200
    data = res.json()
    assert data["full_name"] == "Tên Ban Đầu"
    assert data["display_name"] == "Biệt Danh"
    assert data["daily_goal_minutes"] == 60
    assert data["reminder_time"] == "07:15"


def test_patch_me_can_clear_nullable_fields(client, auth_headers):
    client.patch(
        "/api/me",
        headers=auth_headers,
        json={
            "display_name": "Biệt Danh",
            "avatar_url": "https://example.com/a.png",
            "reminder_time": "21:00",
        },
    )
    res = client.patch(
        "/api/me",
        headers=auth_headers,
        json={
            "display_name": None,
            "avatar_url": None,
            "reminder_time": None,
        },
    )
    assert res.status_code == 200
    data = res.json()
    assert data["display_name"] is None
    assert data["avatar_url"] is None
    assert data["reminder_time"] is None


@pytest.mark.parametrize("minutes", [0, 4, 241, 1000, None])
def test_patch_me_rejects_invalid_daily_goal(client, auth_headers, minutes):
    res = client.patch("/api/me", headers=auth_headers, json={"daily_goal_minutes": minutes})
    assert res.status_code == 422


@pytest.mark.parametrize("bad_time", ["", "8:30", "24:00", "23:60", "12:00:00", "abc"])
def test_patch_me_rejects_invalid_reminder_time(client, auth_headers, bad_time):
    res = client.patch("/api/me", headers=auth_headers, json={"reminder_time": bad_time})
    assert res.status_code == 422


@pytest.mark.parametrize("bad_name", ["", "   ", None])
def test_patch_me_rejects_empty_full_name(client, auth_headers, bad_name):
    res = client.patch("/api/me", headers=auth_headers, json={"full_name": bad_name})
    assert res.status_code == 422


def test_patch_me_cannot_overwrite_xp_or_level(client, auth_headers):
    res = client.patch(
        "/api/me",
        headers=auth_headers,
        json={"xp_total": 99999, "level": "HSK2", "full_name": "Tên Hợp Lệ"},
    )
    assert res.status_code == 200
    data = res.json()
    assert data["xp_total"] == 0
    assert data["level"] == "beginner"
