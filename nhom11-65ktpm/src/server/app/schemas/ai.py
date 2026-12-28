import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.core.config import settings


class ConversationCreate(BaseModel):
    lesson_id: int = Field(description="id bài học vừa học xong")
    focus_grammar_point: str | None = Field(
        default=None, max_length=64, description="id điểm ngữ pháp hay sai muốn ôn riêng"
    )


class SyllablePartsIn(BaseModel):
    initial: str = Field(default="", max_length=4)
    final: str = Field(default="", max_length=8)
    tone: int = Field(default=5, ge=0, le=5)


class SyllableScoreIn(BaseModel):
    hanzi: str = Field(min_length=1, max_length=2)
    expected: SyllablePartsIn
    actual: SyllablePartsIn | None = None
    score: float = Field(ge=0, le=100)
    status: Literal["ok", "warn", "error"]
    errors: list[Literal["initial", "final", "tone", "missing", "extra"]] = Field(
        default_factory=list, max_length=5
    )


class PronunciationIn(BaseModel):
    """Kết quả chấm phát âm một câu nói, cùng định dạng với `/api/pronunciation/assess`."""

    overall: float = Field(ge=0, le=100)
    accuracy: float = Field(ge=0, le=100)
    tone: float = Field(ge=0, le=100)
    fluency: float = Field(ge=0, le=100)
    completeness: float = Field(ge=0, le=100)
    source: Literal["online", "offline"]
    recognized_text: str = Field(default="", max_length=255)
    syllables: list[SyllableScoreIn] = Field(min_length=1, max_length=120)


class MessageCreate(BaseModel):
    content: str = Field(min_length=1, description="Câu trả lời của người học (Hán tự)")
    input_method: Literal["text", "voice"] = "text"

    @field_validator("content")
    @classmethod
    def _limit_length(cls, v: str) -> str:
        v = v.strip()
        if not v:
            raise ValueError("Câu trả lời không được để trống")
        if len(v) > settings.AI_MAX_MESSAGE_CHARS:
            raise ValueError(f"Câu trả lời tối đa {settings.AI_MAX_MESSAGE_CHARS} ký tự")
        return v


class GrammarFeedbackOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    original_sentence: str
    corrected_sentence: str | None
    corrected_pinyin: str | None
    components: list[dict] | None
    errors: list[dict] | None
    error_types: list[str] | None
    grammar_point_ids: list[str] | None
    score: int
    overall_comment_vi: str | None


class AiMessageOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    role: Literal["user", "assistant"]
    content: str
    pinyin: str | None
    translation_vi: str | None
    suggested_replies: list[dict] | None
    input_method: str | None
    pronunciation: dict | None = None
    created_at: datetime
    grammar_feedback: GrammarFeedbackOut | None = None


class ConversationSummaryOut(BaseModel):
    overall_score: float | None
    turns: int
    correct_sentences: int
    error_counts: dict[str, int]
    top_errors: list[dict]
    grammar_points_to_review: list[str]
    comment_vi: str
    # Phiên kết thúc trước khi có chấm phát âm thì không có các trường này.
    pronunciation_score: float | None = None
    spoken_turns: int = 0
    weak_syllables: list[str] = Field(default_factory=list)


class GrammarFocusOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    pattern: str


class ConversationOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    lesson_id: int | None
    provider: str
    model: str
    status: str
    turn_count: int
    max_turns: int
    overall_score: float | None
    focus: GrammarFocusOut | None = None
    summary: ConversationSummaryOut | None
    created_at: datetime
    ended_at: datetime | None
    messages: list[AiMessageOut]
    disclaimer_vi: str = (
        "Phân tích do AI tạo ra và có thể chưa hoàn toàn chính xác. "
        "Hãy đối chiếu với nội dung bài học."
    )


class ConversationListItem(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    lesson_id: int | None
    status: str
    turn_count: int
    max_turns: int
    overall_score: float | None
    created_at: datetime
    ended_at: datetime | None


class GrammarMistakeOut(BaseModel):
    sentence: str
    corrected_sentence: str | None
    span: str
    correction: str
    explanation_vi: str


class GrammarReviewItem(BaseModel):
    key: str = Field(description="id điểm ngữ pháp, hoặc `type:<error_type>` khi lỗi không gắn điểm nào")
    kind: Literal["grammar_point", "error_type"]
    title: str = Field(description="Mẫu câu (vd. `A 是 B`) hoặc tên loại lỗi")
    explanation_vi: str | None
    examples: list[str]
    error_count: int
    lesson_id: int | None = Field(description="Bài để ôn lại cùng AI")
    lesson_title: str | None
    mistakes: list[GrammarMistakeOut] = Field(description="Tối đa 3 câu sai gần nhất")


class GrammarReviewOut(BaseModel):
    answers_analyzed: int
    items: list[GrammarReviewItem]


class AiUsageOut(BaseModel):
    provider: str
    model: str
    available: bool
    messages_used_today: int
    messages_limit: int
    conversations_started_today: int
    conversations_limit: int
