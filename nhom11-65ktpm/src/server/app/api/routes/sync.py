"""Đồng bộ dữ liệu offline-first: đẩy hàng đợi lên server và kéo snapshot về thiết bị."""

from datetime import UTC, datetime

from fastapi import APIRouter, HTTPException, status
from sqlalchemy import or_, select
from sqlalchemy.orm import Session

from app.api.deps import CurrentUser, DbSession
from app.models import (
    Attempt,
    Character,
    LearningEvent,
    Lesson,
    SrsCard,
    Streak,
    SyllableResult,
    User,
    Word,
    WritingAttempt,
)
from app.schemas.auth import UserOut
from app.schemas.progress import EventOut
from app.schemas.sync import (
    PronunciationAttemptSyncPayload,
    SrsCardSyncOut,
    SrsCardSyncPayload,
    StreakSyncOut,
    SyncPullOut,
    SyncPushIn,
    SyncPushOut,
    WordSummarySyncOut,
    WritingAttemptSyncOut,
    WritingAttemptSyncPayload,
)

router = APIRouter(prefix="/sync", tags=["sync"])


def _aware_utc(dt: datetime) -> datetime:
    return dt.astimezone(UTC) if dt.tzinfo else dt.replace(tzinfo=UTC)


def _resolve_word(
    db: Session,
    *,
    word_id: int | None,
    lesson_code: str | None,
    word_code: str | None,
    word_key: str | None,
) -> Word | None:
    if word_id is not None:
        return db.get(Word, word_id)
    if word_key and "/" in word_key and (not lesson_code or not word_code):
        lesson_code, word_code = word_key.split("/", 1)
    if lesson_code and word_code:
        return db.scalar(
            select(Word)
            .join(Lesson, Word.lesson_id == Lesson.id)
            .where(Lesson.code == lesson_code, Word.code == word_code)
        )
    return None


def _upsert_srs_card(
    db: Session,
    user: User,
    item_id,
    payload: SrsCardSyncPayload,
    now: datetime,
) -> tuple[int, int]:
    word = _resolve_word(
        db,
        word_id=payload.word_id,
        lesson_code=payload.lesson_code,
        word_code=payload.word_code,
        word_key=payload.word_key,
    )
    if word is None:
        ref = payload.word_key or f"{payload.lesson_code}/{payload.word_code}" or str(payload.word_id)
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"Không tìm thấy từ vựng để đồng bộ thẻ SRS: {ref}",
        )

    existing_by_id = db.get(SrsCard, item_id)
    if existing_by_id is not None and existing_by_id.user_id != user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Không có quyền cập nhật bản ghi thuộc người dùng khác",
        )

    existing_by_key = db.scalar(
        select(SrsCard).where(
            SrsCard.user_id == user.id,
            SrsCard.word_id == word.id,
            SrsCard.card_type == payload.card_type,
        )
    )

    target = existing_by_id
    if existing_by_key is not None and (target is None or existing_by_key.id != target.id):
        target = existing_by_key

    incoming_updated_at = payload.updated_at or now
    if target is not None:
        existing_updated_at = _aware_utc(target.updated_at) if target.updated_at else None
        if existing_updated_at is None or incoming_updated_at >= existing_updated_at:
            target.word_id = word.id
            target.card_type = payload.card_type
            target.ease_factor = payload.ease_factor
            target.interval_days = payload.interval_days
            target.repetitions = payload.repetitions
            target.lapses = payload.lapses
            target.due_date = payload.due_date
            target.last_reviewed_at = payload.last_reviewed_at
            target.updated_at = incoming_updated_at
            if payload.client_created_at is not None:
                target.client_created_at = payload.client_created_at
            target.synced_at = now
        db.flush()
        return 0, 1

    card = SrsCard(
        id=item_id,
        user_id=user.id,
        word_id=word.id,
        card_type=payload.card_type,
        ease_factor=payload.ease_factor,
        interval_days=payload.interval_days,
        repetitions=payload.repetitions,
        lapses=payload.lapses,
        due_date=payload.due_date,
        last_reviewed_at=payload.last_reviewed_at,
        updated_at=incoming_updated_at,
        client_created_at=payload.client_created_at,
        synced_at=now,
    )
    db.add(card)
    db.flush()
    return 1, 0


def _upsert_writing_attempt(
    db: Session,
    user: User,
    item_id,
    payload: WritingAttemptSyncPayload,
    now: datetime,
) -> tuple[int, int]:
    character_id = payload.character_id
    if character_id is not None:
        if db.get(Character, character_id) is None:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail=f"Không tìm thấy character_id: {character_id}",
            )
    else:
        character_id = db.scalar(
            select(Character.id).where(Character.hanzi == payload.hanzi)
        )

    existing = db.get(WritingAttempt, item_id)
    if existing is not None:
        if existing.user_id != user.id:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Không có quyền cập nhật bản ghi thuộc người dùng khác",
            )
        existing.character_id = character_id
        existing.hanzi = payload.hanzi
        existing.mode = payload.mode
        existing.wrong_strokes = payload.wrong_strokes
        existing.hints_used = payload.hints_used
        existing.score = payload.score
        existing.duration_ms = payload.duration_ms
        existing.stroke_errors = payload.stroke_errors
        if payload.client_created_at is not None:
            existing.client_created_at = payload.client_created_at
        existing.synced_at = now
        db.flush()
        return 0, 1

    attempt = WritingAttempt(
        id=item_id,
        user_id=user.id,
        character_id=character_id,
        hanzi=payload.hanzi,
        mode=payload.mode,
        wrong_strokes=payload.wrong_strokes,
        hints_used=payload.hints_used,
        score=payload.score,
        duration_ms=payload.duration_ms,
        stroke_errors=payload.stroke_errors,
        client_created_at=payload.client_created_at,
        synced_at=now,
    )
    db.add(attempt)
    db.flush()
    return 1, 0


def _build_syllables(payload: PronunciationAttemptSyncPayload) -> list[SyllableResult]:
    if not payload.syllables:
        return []
    return [
        SyllableResult(
            position=s.position,
            hanzi=s.hanzi,
            expected_initial=s.expected_initial,
            expected_final=s.expected_final,
            expected_tone=s.expected_tone,
            actual_initial=s.actual_initial,
            actual_final=s.actual_final,
            actual_tone=s.actual_tone,
            initial_correct=s.initial_correct,
            final_correct=s.final_correct,
            tone_correct=s.tone_correct,
            score=s.score,
        )
        for s in payload.syllables
    ]


def _upsert_pronunciation_attempt(
    db: Session,
    user: User,
    item_id,
    payload: PronunciationAttemptSyncPayload,
    now: datetime,
) -> tuple[int, int]:
    word_id = payload.word_id
    lesson_id = payload.lesson_id
    if word_id is None and (payload.word_key or (payload.lesson_code and payload.word_code)):
        word = _resolve_word(
            db,
            word_id=None,
            lesson_code=payload.lesson_code,
            word_code=payload.word_code,
            word_key=payload.word_key,
        )
        if word is not None:
            word_id = word.id
            if lesson_id is None:
                lesson_id = word.lesson_id

    existing = db.get(Attempt, item_id)
    if existing is not None:
        if existing.user_id != user.id:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Không có quyền cập nhật bản ghi thuộc người dùng khác",
            )
        existing.word_id = word_id
        existing.lesson_id = lesson_id
        existing.reference_text = payload.reference_text
        existing.reference_pinyin = payload.reference_pinyin
        existing.recognized_text = payload.recognized_text
        existing.mode = payload.mode
        existing.overall_score = payload.overall_score
        existing.accuracy_score = payload.accuracy_score
        existing.tone_score = payload.tone_score
        existing.completeness_score = payload.completeness_score
        existing.fluency_score = payload.fluency_score
        existing.duration_ms = payload.duration_ms
        if payload.client_created_at is not None:
            existing.client_created_at = payload.client_created_at
        if payload.syllables is not None:
            existing.syllables = _build_syllables(payload)
        existing.synced_at = now
        db.flush()
        return 0, 1

    attempt = Attempt(
        id=item_id,
        user_id=user.id,
        word_id=word_id,
        lesson_id=lesson_id,
        reference_text=payload.reference_text,
        reference_pinyin=payload.reference_pinyin,
        recognized_text=payload.recognized_text,
        mode=payload.mode,
        overall_score=payload.overall_score,
        accuracy_score=payload.accuracy_score,
        tone_score=payload.tone_score,
        completeness_score=payload.completeness_score,
        fluency_score=payload.fluency_score,
        duration_ms=payload.duration_ms,
        client_created_at=payload.client_created_at,
        synced_at=now,
        syllables=_build_syllables(payload),
    )
    db.add(attempt)
    db.flush()
    return 1, 0


@router.post(
    "/push",
    response_model=SyncPushOut,
    summary="Đẩy lô dữ liệu học tập từ hàng đợi offline lên server (idempotent)",
)
def push_sync_items(
    body: SyncPushIn,
    user: CurrentUser,
    db: DbSession,
) -> SyncPushOut:
    now = datetime.now(UTC)
    accepted = 0
    updated = 0

    for item in body.items:
        payload = item.parsed_payload
        if isinstance(payload, SrsCardSyncPayload):
            inc_acc, inc_upd = _upsert_srs_card(db, user, item.id, payload, now)
        elif isinstance(payload, WritingAttemptSyncPayload):
            inc_acc, inc_upd = _upsert_writing_attempt(db, user, item.id, payload, now)
        elif isinstance(payload, PronunciationAttemptSyncPayload):
            inc_acc, inc_upd = _upsert_pronunciation_attempt(db, user, item.id, payload, now)
        else:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail=f"Loại đồng bộ không được hỗ trợ: {item.kind}",
            )
        accepted += inc_acc
        updated += inc_upd

    db.commit()
    return SyncPushOut(accepted=accepted, updated=updated, synced_at=now)


@router.get(
    "/pull",
    response_model=SyncPullOut,
    summary="Kéo toàn bộ dữ liệu đồng bộ hiện có của người dùng về thiết bị",
)
def pull_sync_data(
    user: CurrentUser,
    db: DbSession,
    since: datetime | None = None,
) -> SyncPullOut:
    now = datetime.now(UTC)
    since_utc = _aware_utc(since) if since is not None else None

    srs_stmt = (
        select(SrsCard, Word, Lesson)
        .join(Word, SrsCard.word_id == Word.id)
        .join(Lesson, Word.lesson_id == Lesson.id)
        .where(SrsCard.user_id == user.id)
        .order_by(SrsCard.updated_at.asc(), SrsCard.id.asc())
    )
    if since_utc is not None:
        srs_stmt = srs_stmt.where(
            or_(SrsCard.synced_at >= since_utc, SrsCard.updated_at >= since_utc)
        )
    srs_rows = db.execute(srs_stmt).all()
    srs_cards = [
        SrsCardSyncOut(
            id=card.id,
            word_id=card.word_id,
            word_key=f"{lesson.code}/{word.code}",
            lesson_code=lesson.code,
            word_code=word.code,
            card_type=card.card_type,
            ease_factor=card.ease_factor,
            interval_days=card.interval_days,
            repetitions=card.repetitions,
            lapses=card.lapses,
            due_date=card.due_date,
            last_reviewed_at=card.last_reviewed_at,
            updated_at=card.updated_at,
            synced_at=card.synced_at,
            word=WordSummarySyncOut(
                id=word.code,
                hanzi=word.hanzi,
                pinyin=word.pinyin,
                hanViet=word.han_viet,
                meaningVi=word.meaning_vi,
                example=word.example,
            ),
        )
        for card, word, lesson in srs_rows
    ]

    writing_stmt = (
        select(WritingAttempt)
        .where(WritingAttempt.user_id == user.id)
        .order_by(WritingAttempt.synced_at.desc(), WritingAttempt.id.desc())
    )
    if since_utc is not None:
        writing_stmt = writing_stmt.where(WritingAttempt.synced_at >= since_utc)
    writing_attempts = [
        WritingAttemptSyncOut.model_validate(row)
        for row in db.scalars(writing_stmt).all()
    ]

    events_stmt = (
        select(LearningEvent)
        .where(LearningEvent.user_id == user.id)
        .order_by(LearningEvent.occurred_at.desc(), LearningEvent.id.desc())
    )
    if since_utc is not None:
        events_stmt = events_stmt.where(LearningEvent.synced_at >= since_utc)
    events = [EventOut.model_validate(row) for row in db.scalars(events_stmt).all()]

    streak_row = db.get(Streak, user.id)
    streak = (
        StreakSyncOut(
            current_streak=streak_row.current_streak,
            longest_streak=streak_row.longest_streak,
            last_active_date=streak_row.last_active_date,
        )
        if streak_row is not None
        else StreakSyncOut()
    )

    return SyncPullOut(
        user=UserOut.model_validate(user),
        xp_total=user.xp_total or 0,
        streak=streak,
        srs_cards=srs_cards,
        writing_attempts=writing_attempts,
        events=events,
        synced_at=now,
    )
