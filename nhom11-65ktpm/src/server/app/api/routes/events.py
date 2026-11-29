"""Sự kiện học tập: app gửi lên sau mỗi hoạt động, các màn tổng hợp đọc lại."""

import uuid
from datetime import datetime

from fastapi import APIRouter, HTTPException, Query
from sqlalchemy import and_, or_, select

from app.api.deps import CurrentUser, DbSession
from app.models import LearningEvent
from app.schemas.progress import EventBatchIn, EventBatchOut, EventOut
from app.services.progress import NewEvent, record_events

router = APIRouter(prefix="/events", tags=["progress"])


@router.post(
    "",
    response_model=EventBatchOut,
    summary="Ghi một lô sự kiện học tập (gửi lại cùng id sẽ được bỏ qua)",
)
def post_events(body: EventBatchIn, user: CurrentUser, db: DbSession) -> EventBatchOut:
    result = record_events(
        db,
        user,
        [
            NewEvent(
                id=e.id, type=e.type, occurred_at=e.occurred_at, xp=e.xp,
                duration_sec=e.duration_sec, score=e.score, ref_id=e.ref_id, data=e.data,
            )
            for e in body.events
        ],
    )
    db.commit()
    return EventBatchOut(**result.__dict__)


@router.get("", response_model=list[EventOut], summary="Sự kiện học tập của tôi, mới nhất trước")
def list_events(
    user: CurrentUser,
    db: DbSession,
    since: datetime | None = None,
    since_synced_at: datetime | None = None,
    type: list[str] | None = Query(default=None, description="Lọc theo loại, có thể lặp lại"),
    limit: int = Query(default=200, ge=1, le=1000),
    offset: int = Query(default=0, ge=0),
    before_occurred_at: datetime | None = None,
    before_id: uuid.UUID | None = None,
) -> list[LearningEvent]:
    if (before_occurred_at is None) != (before_id is None):
        raise HTTPException(
            status_code=422,
            detail="before_occurred_at và before_id phải được truyền cùng nhau.",
        )
    if before_occurred_at is not None and offset:
        raise HTTPException(
            status_code=422,
            detail="Không thể kết hợp cursor với offset.",
        )

    query = select(LearningEvent).where(LearningEvent.user_id == user.id)
    if since is not None:
        query = query.where(LearningEvent.occurred_at >= since)
    if since_synced_at is not None:
        query = query.where(LearningEvent.synced_at >= since_synced_at)
    if type:
        query = query.where(LearningEvent.type.in_(type))
    if before_occurred_at is not None and before_id is not None:
        query = query.where(
            or_(
                LearningEvent.occurred_at < before_occurred_at,
                and_(
                    LearningEvent.occurred_at == before_occurred_at,
                    LearningEvent.id < before_id,
                ),
            )
        )
    elif offset:
        query = query.offset(offset)
    return list(
        db.scalars(
            query.order_by(LearningEvent.occurred_at.desc(), LearningEvent.id.desc())
            .limit(limit)
        )
    )
