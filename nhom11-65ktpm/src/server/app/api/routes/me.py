from datetime import time

from fastapi import APIRouter

from app.api.deps import CurrentUser, DbSession
from app.schemas.auth import UpdateMeRequest, UserOut

router = APIRouter(prefix="/me", tags=["users"])


@router.get("", response_model=UserOut, summary="Thông tin người dùng hiện tại (yêu cầu Bearer token)")
def read_me(user: CurrentUser) -> UserOut:
    return UserOut.model_validate(user)


@router.patch("", response_model=UserOut, summary="Cập nhật hồ sơ người dùng hiện tại")
def update_me(body: UpdateMeRequest, user: CurrentUser, db: DbSession) -> UserOut:
    updates = body.model_dump(exclude_unset=True)
    if "reminder_time" in updates:
        raw_time = updates["reminder_time"]
        if raw_time is None:
            updates["reminder_time"] = None
        else:
            hh, mm = map(int, raw_time.split(":"))
            updates["reminder_time"] = time(hh, mm)
    for field, value in updates.items():
        setattr(user, field, value)
    db.commit()
    db.refresh(user)
    return UserOut.model_validate(user)
