"""Thống kê tiến độ học tập tổng hợp từ daily_stats, streaks và learning_events."""

from __future__ import annotations

from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from fastapi import APIRouter
from sqlalchemy import func, select

from app.api.deps import CurrentUser, DbSession
from app.models import DailyStat, EventType, LearningEvent, Streak, User
from app.schemas.statistics import DailyStatPointOut, StatisticsOut

router = APIRouter(prefix="/me", tags=["statistics"])

_TONE_KEYS = ("1", "2", "3", "4")
_WEEKLY_DAYS = 7
_HEATMAP_DAYS = 84
_MASTERED_HANZI_MIN_SCORE = 80.0
_LEARNED_WORD_MIN_QUALITY = 4


def _user_today(user: User) -> date:
    try:
        tz = ZoneInfo(user.timezone or "Asia/Ho_Chi_Minh")
    except ZoneInfoNotFoundError:
        tz = ZoneInfo("Asia/Ho_Chi_Minh")
    return datetime.now(tz).date()


def _is_number(value: object) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def _build_daily_series(
    by_date: dict[date, DailyStat], today: date, days: int
) -> list[DailyStatPointOut]:
    series: list[DailyStatPointOut] = []
    for offset in range(days - 1, -1, -1):
        day = today - timedelta(days=offset)
        stat = by_date.get(day)
        series.append(
            DailyStatPointOut(
                date=day,
                minutes=stat.minutes_studied if stat is not None else 0,
                xp=stat.xp_earned if stat is not None else 0,
            )
        )
    return series


@router.get(
    "/statistics",
    response_model=StatisticsOut,
    summary="Thống kê tiến độ học tập của người dùng hiện tại",
)
def read_my_statistics(user: CurrentUser, db: DbSession) -> StatisticsOut:
    today = _user_today(user)

    daily_rows = db.scalars(
        select(DailyStat).where(DailyStat.user_id == user.id)
    ).all()
    by_date = {row.stat_date: row for row in daily_rows}
    total_minutes = sum(row.minutes_studied for row in daily_rows)

    weekly_minutes = _build_daily_series(by_date, today, _WEEKLY_DAYS)
    heatmap_days = _build_daily_series(by_date, today, _HEATMAP_DAYS)

    mastered_hanzi_count = (
        db.scalar(
            select(func.count(func.distinct(LearningEvent.ref_id))).where(
                LearningEvent.user_id == user.id,
                LearningEvent.type == EventType.CHARACTER_WRITTEN,
                LearningEvent.score >= _MASTERED_HANZI_MIN_SCORE,
                LearningEvent.ref_id.is_not(None),
                LearningEvent.ref_id != "",
            )
        )
        or 0
    )

    srs_rows = db.execute(
        select(LearningEvent.ref_id, LearningEvent.data).where(
            LearningEvent.user_id == user.id,
            LearningEvent.type == EventType.SRS_REVIEW,
            LearningEvent.ref_id.is_not(None),
            LearningEvent.ref_id != "",
            LearningEvent.data.is_not(None),
        )
    ).all()
    learned_word_refs: set[str] = set()
    for ref_id, data in srs_rows:
        if not isinstance(data, dict):
            continue
        quality = data.get("quality")
        if _is_number(quality) and quality >= _LEARNED_WORD_MIN_QUALITY:
            learned_word_refs.add(ref_id)

    pronunciation_rows = db.scalars(
        select(LearningEvent.data).where(
            LearningEvent.user_id == user.id,
            LearningEvent.type == EventType.PRONUNCIATION_SCORED,
            LearningEvent.data.is_not(None),
        )
    ).all()
    tone_totals = {key: 0.0 for key in _TONE_KEYS}
    tone_counts = {key: 0 for key in _TONE_KEYS}
    for data in pronunciation_rows:
        if not isinstance(data, dict):
            continue
        tones = data.get("tones")
        if not isinstance(tones, dict):
            continue
        for key in _TONE_KEYS:
            value = tones.get(key)
            if _is_number(value):
                tone_totals[key] += max(0.0, min(100.0, float(value)))
                tone_counts[key] += 1

    tone_accuracy = {
        key: round(tone_totals[key] / tone_counts[key], 1) if tone_counts[key] > 0 else 0.0
        for key in _TONE_KEYS
    }

    streak = db.get(Streak, user.id)
    current_streak = 0
    if (
        streak is not None
        and streak.last_active_date is not None
        and streak.last_active_date >= today - timedelta(days=1)
    ):
        current_streak = streak.current_streak
    longest_streak = streak.longest_streak if streak is not None else 0

    return StatisticsOut(
        weekly_minutes=weekly_minutes,
        tone_accuracy=tone_accuracy,
        heatmap_days=heatmap_days,
        mastered_hanzi_count=mastered_hanzi_count,
        learned_words_count=len(learned_word_refs),
        total_minutes=total_minutes,
        current_streak=current_streak,
        longest_streak=longest_streak,
        xp_total=user.xp_total or 0,
    )
