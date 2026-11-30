import uuid
from typing import Literal

from pydantic import BaseModel, Field


class LeaderboardEntryOut(BaseModel):
    user_id: uuid.UUID
    display_name: str
    avatar_url: str | None = None
    level: str
    xp: int = Field(ge=0)
    rank: int = Field(ge=1)


class LeaderboardOut(BaseModel):
    period: Literal["week", "all"]
    top: list[LeaderboardEntryOut]
    my_rank: int | None = Field(default=None, ge=1)
    my_xp: int | None = Field(default=None, ge=0)
