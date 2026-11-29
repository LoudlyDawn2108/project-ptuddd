from datetime import date

from pydantic import BaseModel, Field


class DailyStatPointOut(BaseModel):
    date: date
    minutes: int = Field(ge=0)
    xp: int = Field(ge=0)


class StatisticsOut(BaseModel):
    weekly_minutes: list[DailyStatPointOut]
    tone_accuracy: dict[str, float]
    heatmap_days: list[DailyStatPointOut]
    mastered_hanzi_count: int = Field(ge=0)
    learned_words_count: int = Field(ge=0)
    total_minutes: int = Field(ge=0)
    current_streak: int = Field(ge=0)
    longest_streak: int = Field(ge=0)
    xp_total: int = Field(ge=0)
