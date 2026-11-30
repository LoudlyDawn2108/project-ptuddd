import uuid
from datetime import UTC, date, datetime
from typing import Any, Literal, Self

from pydantic import AliasChoices, BaseModel, ConfigDict, Field, field_validator, model_validator

from app.schemas.auth import UserOut
from app.schemas.progress import EventOut

SyncKind = Literal["srs_card", "writing_attempt", "pronunciation_attempt"]
SrsCardTypeName = Literal["hanzi_meaning", "audio_hanzi", "pinyin_write"]
WritingModeName = Literal["watch", "trace", "free"]
PronunciationModeName = Literal["offline", "online"]


def _parse_due_date(value: Any) -> Any:
    if isinstance(value, date) and not isinstance(value, datetime):
        return value
    if isinstance(value, datetime):
        return value.date()
    if isinstance(value, str):
        raw = value.strip()
        if "T" in raw or " " in raw:
            normalized = raw[:-1] + "+00:00" if raw.endswith("Z") else raw
            return datetime.fromisoformat(normalized).date()
        return date.fromisoformat(raw)
    return value


def _ensure_utc(dt: datetime | None) -> datetime | None:
    if dt is None:
        return None
    return dt.astimezone(UTC) if dt.tzinfo else dt.replace(tzinfo=UTC)


class SrsCardSyncPayload(BaseModel):
    id: uuid.UUID | None = None
    word_id: int | None = Field(default=None, gt=0)
    word_key: str | None = Field(default=None, min_length=1, max_length=130)
    lesson_code: str | None = Field(default=None, min_length=1, max_length=64)
    word_code: str | None = Field(default=None, min_length=1, max_length=64)
    card_type: SrsCardTypeName
    ease_factor: float = Field(default=2.5, ge=1.3, le=5.0)
    interval_days: int = Field(default=0, ge=0)
    repetitions: int = Field(default=0, ge=0)
    lapses: int = Field(default=0, ge=0)
    due_date: date
    last_reviewed_at: datetime | None = None
    updated_at: datetime | None = None
    client_created_at: datetime | None = None

    @field_validator("due_date", mode="before")
    @classmethod
    def _normalize_due_date(cls, v: Any) -> Any:
        return _parse_due_date(v)

    @field_validator("last_reviewed_at", "updated_at", "client_created_at")
    @classmethod
    def _normalize_dt(cls, v: datetime | None) -> datetime | None:
        return _ensure_utc(v)

    @model_validator(mode="after")
    def _validate_word_ref(self) -> Self:
        if self.word_id is not None:
            return self
        if self.word_key is not None:
            if "/" not in self.word_key:
                raise ValueError("word_key phải có định dạng <lesson_code>/<word_code>")
            lesson_part, word_part = self.word_key.split("/", 1)
            if not lesson_part or not word_part:
                raise ValueError("word_key phải có định dạng <lesson_code>/<word_code>")
            if self.lesson_code is None:
                self.lesson_code = lesson_part
            if self.word_code is None:
                self.word_code = word_part
            return self
        if self.lesson_code is not None and self.word_code is not None:
            self.word_key = f"{self.lesson_code}/{self.word_code}"
            return self
        raise ValueError("Thiếu word_key hoặc lesson_code và word_code")


class WritingAttemptSyncPayload(BaseModel):
    id: uuid.UUID | None = None
    character_id: int | None = Field(default=None, gt=0)
    hanzi: str = Field(min_length=1, max_length=4)
    mode: WritingModeName
    wrong_strokes: int = Field(default=0, ge=0)
    hints_used: int = Field(default=0, ge=0)
    score: float = Field(ge=0.0, le=100.0)
    duration_ms: int | None = Field(default=None, ge=0)
    stroke_errors: list[Any] | None = None
    client_created_at: datetime | None = Field(
        default=None,
        validation_alias=AliasChoices("client_created_at", "created_at"),
    )

    @field_validator("client_created_at")
    @classmethod
    def _normalize_dt(cls, v: datetime | None) -> datetime | None:
        return _ensure_utc(v)


class SyllableResultSyncPayload(BaseModel):
    position: int = Field(ge=0)
    hanzi: str | None = Field(default=None, max_length=4)
    expected_initial: str | None = Field(default=None, max_length=8)
    expected_final: str | None = Field(default=None, max_length=8)
    expected_tone: int | None = Field(default=None, ge=1, le=5)
    actual_initial: str | None = Field(default=None, max_length=8)
    actual_final: str | None = Field(default=None, max_length=8)
    actual_tone: int | None = Field(default=None, ge=1, le=5)
    initial_correct: bool = False
    final_correct: bool = False
    tone_correct: bool = False
    score: float | None = Field(default=None, ge=0.0, le=100.0)


class PronunciationAttemptSyncPayload(BaseModel):
    id: uuid.UUID | None = None
    word_id: int | None = Field(default=None, gt=0)
    lesson_id: int | None = Field(default=None, gt=0)
    word_key: str | None = Field(default=None, max_length=130)
    lesson_code: str | None = Field(default=None, max_length=64)
    word_code: str | None = Field(default=None, max_length=64)
    reference_text: str = Field(min_length=1, max_length=255)
    reference_pinyin: str | None = Field(default=None, max_length=255)
    recognized_text: str | None = Field(default=None, max_length=255)
    mode: PronunciationModeName = Field(
        validation_alias=AliasChoices("mode", "source"),
    )
    overall_score: float = Field(
        ge=0.0,
        le=100.0,
        validation_alias=AliasChoices("overall_score", "overall"),
    )
    accuracy_score: float | None = Field(
        default=None,
        ge=0.0,
        le=100.0,
        validation_alias=AliasChoices("accuracy_score", "accuracy"),
    )
    tone_score: float | None = Field(
        default=None,
        ge=0.0,
        le=100.0,
        validation_alias=AliasChoices("tone_score", "tone"),
    )
    completeness_score: float | None = Field(
        default=None,
        ge=0.0,
        le=100.0,
        validation_alias=AliasChoices("completeness_score", "completeness"),
    )
    fluency_score: float | None = Field(
        default=None,
        ge=0.0,
        le=100.0,
        validation_alias=AliasChoices("fluency_score", "fluency"),
    )
    duration_ms: int | None = Field(default=None, ge=0)
    client_created_at: datetime | None = Field(
        default=None,
        validation_alias=AliasChoices("client_created_at", "created_at"),
    )
    syllables: list[SyllableResultSyncPayload] | None = None

    @field_validator("client_created_at")
    @classmethod
    def _normalize_dt(cls, v: datetime | None) -> datetime | None:
        return _ensure_utc(v)


class SyncPushItemIn(BaseModel):
    id: uuid.UUID
    kind: SyncKind
    payload: dict[str, Any]

    parsed_payload: SrsCardSyncPayload | WritingAttemptSyncPayload | PronunciationAttemptSyncPayload | None = Field(
        default=None,
        exclude=True,
    )

    @model_validator(mode="after")
    def _validate_payload_by_kind(self) -> Self:
        if self.kind == "srs_card":
            self.parsed_payload = SrsCardSyncPayload.model_validate(self.payload)
        elif self.kind == "writing_attempt":
            self.parsed_payload = WritingAttemptSyncPayload.model_validate(self.payload)
        elif self.kind == "pronunciation_attempt":
            self.parsed_payload = PronunciationAttemptSyncPayload.model_validate(self.payload)
        return self


class SyncPushIn(BaseModel):
    items: list[SyncPushItemIn] = Field(min_length=1, max_length=200)


class SyncPushOut(BaseModel):
    accepted: int
    updated: int
    synced_at: datetime


class StreakSyncOut(BaseModel):
    current_streak: int = 0
    longest_streak: int = 0
    last_active_date: date | None = None


class WordSummarySyncOut(BaseModel):
    id: str
    hanzi: str
    pinyin: str
    hanViet: str | None = None
    meaningVi: str
    example: dict[str, Any] | None = None


class SrsCardSyncOut(BaseModel):
    id: uuid.UUID
    word_id: int
    word_key: str
    lesson_code: str
    word_code: str
    card_type: str
    ease_factor: float
    interval_days: int
    repetitions: int
    lapses: int
    due_date: date
    last_reviewed_at: datetime | None = None
    updated_at: datetime
    synced_at: datetime
    word: WordSummarySyncOut


class WritingAttemptSyncOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    character_id: int | None = None
    hanzi: str
    mode: str
    wrong_strokes: int
    hints_used: int
    score: float
    duration_ms: int | None = None
    stroke_errors: list[Any] | None = None
    client_created_at: datetime | None = None
    synced_at: datetime


class SyncPullOut(BaseModel):
    user: UserOut
    xp_total: int
    streak: StreakSyncOut
    srs_cards: list[SrsCardSyncOut]
    writing_attempts: list[WritingAttemptSyncOut]
    events: list[EventOut]
    synced_at: datetime
