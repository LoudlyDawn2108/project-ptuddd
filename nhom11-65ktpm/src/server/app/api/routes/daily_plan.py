"""API Kế hoạch học hôm nay (`GET /api/daily-plan`) cho Trang chủ (#31)."""

from __future__ import annotations

from datetime import timedelta

from fastapi import APIRouter
from sqlalchemy import func, select

from app.api.deps import CurrentUser, DbSession
from app.api.routes.statistics import _user_today
from app.models import DailyStat, EventType, LearningEvent, SrsCard, Streak
from app.schemas.daily_plan import DailyPlanNextNodeOut, DailyPlanOut
from app.services.path import build_path_out

router = APIRouter(prefix="/daily-plan", tags=["home"])

_WEAK_HANZI_THRESHOLD = 70.0
_MAX_WEAK_HANZI = 6
# Chỉ xét các lần luyện viết gần đây: không quét toàn bộ lịch sử ở mỗi lần mở Trang chủ.
_RECENT_WRITING_EVENTS = 300


@router.get(
    "",
    response_model=DailyPlanOut,
    summary="Kế hoạch học tập hôm nay và tiến độ tổng quan của người dùng",
)
def read_daily_plan(user: CurrentUser, db: DbSession) -> DailyPlanOut:
    today = _user_today(user)

    today_stat = db.scalar(
        select(DailyStat).where(
            DailyStat.user_id == user.id,
            DailyStat.stat_date == today,
        )
    )
    minutes_today = today_stat.minutes_studied if today_stat is not None else 0
    xp_today = today_stat.xp_earned if today_stat is not None else 0

    streak = db.get(Streak, user.id)
    current_streak = 0
    if (
        streak is not None
        and streak.last_active_date is not None
        and streak.last_active_date >= today - timedelta(days=1)
    ):
        current_streak = streak.current_streak
    longest_streak = streak.longest_streak if streak is not None else 0

    due_cards_count = (
        db.scalar(
            select(func.count())
            .select_from(SrsCard)
            .where(SrsCard.user_id == user.id, SrsCard.due_date <= today)
        )
        or 0
    )

    path_out = build_path_out(db, user)
    next_node_out: DailyPlanNextNodeOut | None = None
    if path_out.next_node_id is not None:
        for stage in path_out.stages:
            for node in stage.nodes:
                if node.id == path_out.next_node_id:
                    next_node_out = DailyPlanNextNodeOut(
                        id=node.id,
                        title=node.title,
                        node_type=node.node_type,
                        lesson_id=node.lesson_id,
                        xp_reward=node.xp_reward,
                        stage_level=stage.level,
                    )
                    break
            if next_node_out is not None:
                break

    # Lấy các chữ Hán có lần luyện viết gần nhất dưới 70 điểm (ưu tiên mới nhất).
    writing_rows = db.execute(
        select(LearningEvent.ref_id, LearningEvent.score)
        .where(
            LearningEvent.user_id == user.id,
            LearningEvent.type == EventType.CHARACTER_WRITTEN,
            LearningEvent.ref_id.is_not(None),
            LearningEvent.ref_id != "",
            LearningEvent.score.is_not(None),
        )
        .order_by(LearningEvent.occurred_at.desc(), LearningEvent.id.desc())
        .limit(_RECENT_WRITING_EVENTS)
    ).all()
    seen_hanzi: set[str] = set()
    weak_hanzi: list[str] = []
    for ref_id, score in writing_rows:
        ch = (ref_id or "").strip()
        if not ch or ch in seen_hanzi:
            continue
        seen_hanzi.add(ch)
        if score is not None and score < _WEAK_HANZI_THRESHOLD:
            weak_hanzi.append(ch)
            if len(weak_hanzi) >= _MAX_WEAK_HANZI:
                break

    return DailyPlanOut(
        current_streak=current_streak,
        longest_streak=longest_streak,
        xp_total=user.xp_total or 0,
        xp_today=xp_today,
        minutes_today=minutes_today,
        daily_goal_minutes=max(1, user.daily_goal_minutes or 15),
        due_cards_count=due_cards_count,
        placement_done=bool(user.placement_done),
        next_node=next_node_out,
        weak_hanzi=weak_hanzi,
    )
