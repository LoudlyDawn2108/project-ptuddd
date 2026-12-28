"""Schema API Kiểm tra đầu vào (#30)."""

from __future__ import annotations

import uuid
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

PlacementLevel = Literal["beginner", "HSK1", "HSK2"]


class PlacementAnswerIn(BaseModel):
    question_id: str = Field(min_length=1, max_length=64)
    selected_index: int = Field(ge=0)


class PlacementTestIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    answers: list[PlacementAnswerIn] = Field(min_length=1)
    duration_sec: int = Field(default=0, ge=0, le=14400)
    event_id: uuid.UUID | None = None


class PlacementBreakdownOut(BaseModel):
    pinyin_correct: int
    pinyin_total: int
    hsk1_correct: int
    hsk1_total: int
    hsk2_correct: int
    hsk2_total: int


class StartingNodeOut(BaseModel):
    id: int
    title: str
    order_index: int
    node_type: str
    lesson_id: int | None
    stage_id: int
    stage_code: str
    stage_title: str
    stage_level: str


class PlacementTestOut(BaseModel):
    assigned_level: PlacementLevel
    score: float
    correct_count: int | None = None
    total_questions: int | None = None
    breakdown: PlacementBreakdownOut | None = None
    unlocked_count: int
    placement_done: bool
    starting_node: StartingNodeOut | None = None
