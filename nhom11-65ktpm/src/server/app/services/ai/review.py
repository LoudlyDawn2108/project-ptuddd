"""Gợi ý ôn ngữ pháp: gom các lỗi AI đã chỉ ra ở những câu trả lời gần đây của người học.

Một điểm ngữ pháp vào danh sách khi người học dùng sai, và tự rời danh sách khi đã dùng
đúng lại `POINT_FIXED_AFTER` câu liên tiếp. Lỗi không gắn được với điểm ngữ pháp nào của
bài học thì gom theo loại lỗi (vd. "Sai / thiếu lượng từ").
"""

from dataclasses import dataclass, field

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import AiConversation, AiMessage, Course, GrammarFeedback, Lesson, User
from app.services.ai.service import ERROR_TYPE_LABELS_VI

RECENT_ANSWERS = 60
MAX_ITEMS = 5
MAX_MISTAKES = 3
POINT_FIXED_AFTER = 2
# Câu đúng không cho biết người học có gặp lại loại lỗi đó không, nên cần nhiều câu hơn.
TYPE_FIXED_AFTER = 5


@dataclass
class _Weakness:
    error_count: int = 0
    correct_streak: int = 0
    last_error: int = 0  # thứ tự câu sai gần nhất
    lesson_id: int | None = None
    mistakes: list[dict] = field(default_factory=list)


def _catalogue(db: Session) -> dict[str, tuple[dict, Lesson]]:
    """id điểm ngữ pháp -> (điểm ngữ pháp, bài dạy điểm đó đầu tiên)."""
    lessons = db.scalars(
        select(Lesson)
        .join(Course, Lesson.course_id == Course.id)
        .order_by(Course.order_index, Lesson.order_index, Lesson.id)
    )
    points: dict[str, tuple[dict, Lesson]] = {}
    for lesson in lessons:
        for gp in lesson.grammar_points or []:
            if gp.get("id"):
                points.setdefault(gp["id"], (gp, lesson))
    return points


def build_grammar_review(db: Session, user: User) -> dict:
    rows = db.execute(
        select(GrammarFeedback, AiConversation.lesson_id)
        .join(AiMessage, GrammarFeedback.message_id == AiMessage.id)
        .join(AiConversation, AiMessage.conversation_id == AiConversation.id)
        .where(GrammarFeedback.user_id == user.id)
        .order_by(AiMessage.created_at.desc())
        .limit(RECENT_ANSWERS)
    ).all()
    points = _catalogue(db)

    weaknesses: dict[str, _Weakness] = {}
    for index, (feedback, lesson_id) in enumerate(reversed(rows)):
        wrong: set[str] = set()
        for error in feedback.errors or []:
            point_id = error.get("grammar_point_id")
            error_type = error.get("error_type", "other")
            if point_id in points:
                key = point_id
            elif error_type in ERROR_TYPE_LABELS_VI and error_type != "other":
                key = f"type:{error_type}"
            else:
                continue  # "Lỗi khác": không nói được người học nên ôn gì
            wrong.add(key)
            weakness = weaknesses.setdefault(key, _Weakness())
            weakness.error_count += 1
            weakness.last_error = index
            weakness.lesson_id = lesson_id
            weakness.mistakes.append(
                {
                    "sentence": feedback.original_sentence,
                    "corrected_sentence": feedback.corrected_sentence,
                    "span": error.get("span") or "",
                    "correction": error.get("correction") or "",
                    "explanation_vi": error.get("explanation_vi") or "",
                }
            )
        used = set(feedback.grammar_point_ids or [])
        for key, weakness in weaknesses.items():
            if key in wrong:
                weakness.correct_streak = 0
            elif key.startswith("type:") or key in used:
                weakness.correct_streak += 1

    def still_weak(key: str, weakness: _Weakness) -> bool:
        fixed_after = TYPE_FIXED_AFTER if key.startswith("type:") else POINT_FIXED_AFTER
        return weakness.correct_streak < fixed_after

    ranked = sorted(
        ((k, w) for k, w in weaknesses.items() if still_weak(k, w)),
        key=lambda item: (-item[1].error_count, -item[1].last_error),
    )[:MAX_ITEMS]

    titles = {
        lesson.id: lesson.title
        for lesson in db.scalars(
            select(Lesson).where(Lesson.id.in_({w.lesson_id for _, w in ranked if w.lesson_id}))
        )
    }
    items = []
    for key, weakness in ranked:
        item = {
            "key": key,
            "error_count": weakness.error_count,
            "mistakes": weakness.mistakes[::-1][:MAX_MISTAKES],
        }
        if key in points:
            point, lesson = points[key]
            item |= {
                "kind": "grammar_point",
                "title": point.get("pattern") or key,
                "explanation_vi": point.get("explanationVi"),
                "examples": point.get("examples") or [],
                "lesson_id": lesson.id,
                "lesson_title": lesson.title,
            }
        else:
            item |= {
                "kind": "error_type",
                "title": ERROR_TYPE_LABELS_VI[key.removeprefix("type:")],
                "explanation_vi": None,
                "examples": [],
                "lesson_id": weakness.lesson_id,
                "lesson_title": titles.get(weakness.lesson_id),
            }
        items.append(item)
    return {"answers_analyzed": len(rows), "items": items}
