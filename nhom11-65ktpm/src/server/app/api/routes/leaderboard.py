"""Bảng xếp hạng XP tuần và toàn thời gian (không lộ thông tin email)."""

from __future__ import annotations

from datetime import datetime, timedelta
from typing import Literal
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Query
from sqlalchemy import and_, func, or_, select

from app.api.deps import DbSession, OptionalCurrentUser
from app.models import DailyStat, User, UserStatus
from app.schemas.leaderboard import LeaderboardEntryOut, LeaderboardOut

router = APIRouter(prefix="/leaderboard", tags=["leaderboard"])

_LEADERBOARD_TZ = ZoneInfo("Asia/Ho_Chi_Minh")
_WEEKLY_DAYS = 7


def _public_display_name(user: User) -> str:
    display = (user.display_name or "").strip()
    if display:
        return display
    full = (user.full_name or "").strip()
    return full or "Học viên"


def _xp_expression(db_period: Literal["week", "all"], db_subq):
    if db_period == "all":
        return func.coalesce(User.xp_total, 0)
    return func.coalesce(db_subq.c.xp, 0)


@router.get(
    "",
    response_model=LeaderboardOut,
    summary="Bảng xếp hạng XP theo tuần hoặc toàn thời gian",
)
def read_leaderboard(
    db: DbSession,
    current_user: OptionalCurrentUser,
    period: Literal["week", "all"] = Query(default="week"),
    limit: int = Query(default=20, ge=1, le=100),
) -> LeaderboardOut:
    today = datetime.now(_LEADERBOARD_TZ).date()
    week_start = today - timedelta(days=_WEEKLY_DAYS - 1)

    weekly_xp_subq = (
        select(
            DailyStat.user_id.label("user_id"),
            func.coalesce(func.sum(DailyStat.xp_earned), 0).label("xp"),
        )
        .where(
            DailyStat.stat_date >= week_start,
            DailyStat.stat_date <= today,
        )
        .group_by(DailyStat.user_id)
        .subquery()
    )

    xp_col = _xp_expression(period, weekly_xp_subq)

    base_stmt = select(User, xp_col.label("period_xp"))
    if period == "week":
        base_stmt = base_stmt.outerjoin(weekly_xp_subq, weekly_xp_subq.c.user_id == User.id)

    top_rows = db.execute(
        base_stmt.where(User.status == UserStatus.ACTIVE, xp_col > 0)
        .order_by(
            xp_col.desc(),
            User.xp_total.desc(),
            User.created_at.asc(),
            User.id.asc(),
        )
        .limit(limit)
    ).all()

    top: list[LeaderboardEntryOut] = []
    rank_by_user_id: dict = {}
    xp_by_user_id: dict = {}
    for idx, (u, row_xp) in enumerate(top_rows, start=1):
        xp_value = int(row_xp or 0)
        rank_by_user_id[u.id] = idx
        xp_by_user_id[u.id] = xp_value
        top.append(
            LeaderboardEntryOut(
                user_id=u.id,
                display_name=_public_display_name(u),
                avatar_url=u.avatar_url,
                level=u.level,
                xp=xp_value,
                rank=idx,
            )
        )

    my_rank: int | None = None
    my_xp: int | None = None
    if current_user is not None:
        if current_user.id in rank_by_user_id:
            my_rank = rank_by_user_id[current_user.id]
            my_xp = xp_by_user_id[current_user.id]
        else:
            if period == "all":
                my_xp = int(current_user.xp_total or 0)
            else:
                my_xp = int(
                    db.scalar(
                        select(func.coalesce(func.sum(DailyStat.xp_earned), 0)).where(
                            DailyStat.user_id == current_user.id,
                            DailyStat.stat_date >= week_start,
                            DailyStat.stat_date <= today,
                        )
                    )
                    or 0
                )

            ahead_stmt = select(func.count()).select_from(User)
            if period == "week":
                ahead_stmt = ahead_stmt.outerjoin(
                    weekly_xp_subq, weekly_xp_subq.c.user_id == User.id
                )

            my_total_xp = int(current_user.xp_total or 0)
            ahead_condition = or_(
                xp_col > my_xp,
                and_(xp_col == my_xp, User.xp_total > my_total_xp),
                and_(
                    xp_col == my_xp,
                    User.xp_total == my_total_xp,
                    User.created_at < current_user.created_at,
                ),
                and_(
                    xp_col == my_xp,
                    User.xp_total == my_total_xp,
                    User.created_at == current_user.created_at,
                    User.id < current_user.id,
                ),
            )
            ahead_count = (
                db.scalar(
                    ahead_stmt.where(
                        User.status == UserStatus.ACTIVE,
                        User.id != current_user.id,
                        ahead_condition,
                    )
                )
                or 0
            )
            my_rank = int(ahead_count) + 1

    return LeaderboardOut(
        period=period,
        top=top,
        my_rank=my_rank,
        my_xp=my_xp,
    )
