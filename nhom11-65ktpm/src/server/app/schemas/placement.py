"""Schema API Kiểm tra đầu vào (#30)."""

from __future__ import annotations

import uuid
from typing import Literal

from pydantic import BaseModel, Field, model_validator

PlacementLevel = Literal["beginner", "HSK1", "HSK2"]


class PlacementAnswerIn(BaseModel):
    question_id: str = Field(min_length=1, max_length=64)
    selected_index: int = Field(ge=0, le=10)


class PlacementBreakdownIn(BaseModel):
    pinyin_correct: int = Field(ge=0, le=50)
    pinyin_total: int = Field(default=5, ge=1, le=50)
    hsk1_correct: int = Field(ge=0, le=50)
    hsk1_total: int = Field(default=5, ge=1, le=50)
    hsk2_correct: int = Field(ge=0, le=50)
    hsk2_total: int = Field(default=5, ge=1, le=50)

    @model_validator(mode="after")
    def _validate_counts(self) -> PlacementBreakdownIn:
        if self.pinyin_correct > self.pinyin_total:
            raise ValueError("pinyin_correct không được vượt quá pinyin_total")
        if self.hsk1_correct > self.hsk1_total:
            raise ValueError("hsk1_correct không được vượt quá hsk1_total")
        if self.hsk2_correct > self.hsk2_total:
            raise ValueError("hsk2_correct không được vượt quá hsk2_total")
        return self


class PlacementTestIn(BaseModel):
    answers: list[PlacementAnswerIn] | None = None
    breakdown: PlacementBreakdownIn | None = None
    score: float | None = Field(default=None, ge=0, le=100)
    duration_sec: int = Field(default=0, ge=0, le=14400)
    event_id: uuid.UUID | None = None

    @model_validator(mode="after")
    def _require_input(self) -> PlacementTestIn:
        has_answers = bool(self.answers)
        if not has_answers and self.breakdown is None and self.score is None:
            raise ValueError(
                "Cần gửi ít nhất một trong: answers, breakdown hoặc score."
            )
        return self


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
