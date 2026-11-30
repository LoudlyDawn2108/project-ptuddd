"""Schema API Kế hoạch học hôm nay (Home Dashboard)."""

from pydantic import BaseModel, Field


class DailyPlanNextNodeOut(BaseModel):
    id: int
    title: str
    node_type: str
    lesson_id: int | None = None
    xp_reward: int = Field(default=20, ge=0)
    # Trình độ của chặng chứa node (HSK1/HSK2): bài kiểm tra chặng cần biết để lấy đúng đề.
    stage_level: str | None = None


class DailyPlanOut(BaseModel):
    current_streak: int = Field(ge=0)
    longest_streak: int = Field(ge=0)
    xp_total: int = Field(ge=0)
    xp_today: int = Field(ge=0)
    minutes_today: int = Field(ge=0)
    daily_goal_minutes: int = Field(ge=1)
    due_cards_count: int = Field(ge=0)
    placement_done: bool
    next_node: DailyPlanNextNodeOut | None = None
    weak_hanzi: list[str] = Field(default_factory=list)
