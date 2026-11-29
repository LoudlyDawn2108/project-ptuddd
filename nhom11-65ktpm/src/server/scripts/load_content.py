"""Validate and upsert lesson JSON files into PostgreSQL.

    cd nhom11-65ktpm/src/server
    python -m scripts.load_content
    python -m scripts.load_content --data-dir ../../data/lessons
    python -m scripts.load_content --prune-lessons
    python -m scripts.load_content --remap-word-code hsk1-greetings-01:ni-hao=nihao
    python -m scripts.load_content --remap-lesson-code old-code=new-code

`--remap-lesson-code` updates server-side records only. Events already queued
offline on a device can retain the old code until the app syncs its history.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path

from pydantic import ValidationError
from sqlalchemy import select, update
from sqlalchemy.orm import Session, selectinload

from app.db.session import get_session_factory
from app.models.ai import AiConversation
from app.models.content import Course, Lesson, Word
from app.models.path import PathNode
from app.models.practice import SrsCard
from app.models.progress import EventType, LearningEvent
from app.models.pronunciation import Attempt
from app.schemas.content import LessonContent


def _default_data_dir() -> Path:
    env_data_dir = os.environ.get("LESSONS_DATA_DIR")
    if env_data_dir:
        return Path(env_data_dir)
    return Path(__file__).resolve().parents[3] / "data" / "lessons"


DATA_DIR = _default_data_dir()

COURSE_META: dict[str, tuple[str, str, int]] = {
    "PINYIN": ("Pinyin", "Khóa học nền tảng phát âm tiếng Trung.", 0),
    "HSK1": ("HSK 1", "Giáo trình HSK cấp 1 và các mẫu câu cơ bản.", 1),
    "HSK2": ("HSK 2", "Giáo trình HSK cấp 2 và các mẫu câu cơ bản.", 2),
}


def read_lesson_files(data_dir: Path = DATA_DIR) -> list[LessonContent]:
    """Read and Pydantic-validate every lesson JSON file before touching the database."""
    files = sorted(data_dir.glob("**/lesson-*.json"))
    if not files:
        raise ValueError(f"Không tìm thấy file lesson-*.json trong {data_dir}")

    lessons: list[LessonContent] = []
    seen_codes: set[str] = set()
    seen_orders: set[tuple[str, int]] = set()
    for path in files:
        try:
            raw = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            raise ValueError(f"{path}: không đọc được JSON: {exc}") from exc

        try:
            lesson = LessonContent.model_validate(raw)
        except ValidationError as exc:
            raise ValueError(f"{path}: dữ liệu bài học không hợp lệ:\n{exc}") from exc

        if lesson.id in seen_codes:
            raise ValueError(f"{path}: mã bài học '{lesson.id}' bị trùng")
        seen_codes.add(lesson.id)

        order_key = (lesson.level, lesson.order)
        if order_key in seen_orders:
            raise ValueError(
                f"{path}: thứ tự bài học order={lesson.order} bị trùng trong cấp {lesson.level}"
            )
        seen_orders.add(order_key)
        lessons.append(lesson)

    return sorted(
        lessons,
        key=lambda item: (COURSE_META.get(item.level, ("", "", 99))[2], item.order, item.id),
    )


def _topics_by_level(specs: list[LessonContent]) -> dict[str, list[str]]:
    topics_by_level: dict[str, list[str]] = {}
    for spec in specs:
        if spec.topic:
            topics = topics_by_level.setdefault(spec.level, [])
            if spec.topic not in topics:
                topics.append(spec.topic)
    return topics_by_level


def _upsert_course(
    db: Session,
    level: str,
    topics: list[str],
) -> Course:
    course = db.scalar(select(Course).where(Course.code == level))
    title, default_desc, order_index = COURSE_META.get(level, (level, f"Khóa học {level}.", 99))
    if course is None:
        course = Course(code=level, title=title)
        db.add(course)
    course.title = title
    course.description = (
        f"Từ vựng sơ cấp theo chủ đề: {', '.join(topics)}." if topics else default_desc
    )
    course.order_index = order_index
    db.flush()
    return course


def _upsert_lesson(db: Session, course: Course, spec: LessonContent) -> Lesson:
    lesson = db.scalar(select(Lesson).where(Lesson.code == spec.id))
    if lesson is None:
        lesson = Lesson(code=spec.id, course_id=course.id)
        db.add(lesson)
    lesson.course_id = course.id
    lesson.order_index = spec.order
    lesson.title = spec.title
    lesson.description = spec.description
    lesson.topic = spec.topic
    lesson.grammar_points = [
        point.model_dump(by_alias=True) for point in spec.grammar_points
    ]
    lesson.ai_scenario = spec.ai_scenario.model_dump(by_alias=True)
    lesson.schema_version = spec.schema_version
    lesson.content_version = spec.content_version
    db.flush()

    existing_words = {word.code: word for word in lesson.words}
    wanted_word_ids = {word.id for word in spec.vocabulary}
    hsk_level = int(spec.level[3:]) if spec.level.startswith("HSK") and spec.level[3:].isdigit() else None

    for stale_code in existing_words.keys() - wanted_word_ids:
        lesson.words.remove(existing_words[stale_code])

    for order_index, word_spec in enumerate(spec.vocabulary):
        word = existing_words.get(word_spec.id)
        if word is None:
            word = Word(lesson_id=lesson.id, code=word_spec.id)
            lesson.words.append(word)
        word.order_index = order_index
        word.hanzi = word_spec.hanzi
        word.pinyin = word_spec.pinyin
        word.han_viet = word_spec.han_viet
        word.meaning_vi = word_spec.meaning_vi
        word.example = (
            word_spec.example.model_dump(by_alias=True)
            if word_spec.example is not None
            else None
        )
        word.hsk_level = hsk_level
        word.content_version = spec.content_version

    return lesson


def _stale_lessons(
    db: Session,
    specs: list[LessonContent],
    preserved_codes: set[str] | None = None,
) -> list[Lesson]:
    current_codes = {spec.id for spec in specs} | (preserved_codes or set())
    return db.scalars(
        select(Lesson)
        .where(Lesson.code.not_in(current_codes))
        .options(selectinload(Lesson.words))
    ).all()


def _validate_safe_lesson_removals(
    db: Session,
    stale_lessons: list[Lesson],
) -> None:
    if not stale_lessons:
        return

    lesson_by_id = {lesson.id: lesson for lesson in stale_lessons}
    word_ids = [word.id for lesson in stale_lessons for word in lesson.words]
    referenced_word_ids = (
        set(
            db.scalars(
                select(SrsCard.word_id).where(SrsCard.word_id.in_(word_ids))
            ).all()
        )
        if word_ids
        else set()
    )
    attempt_lesson_ids = set(
        db.scalars(
            select(Attempt.lesson_id).where(Attempt.lesson_id.in_(lesson_by_id))
        ).all()
    )
    attempt_word_ids = (
        set(
            db.scalars(
                select(Attempt.word_id).where(Attempt.word_id.in_(word_ids))
            ).all()
        )
        if word_ids
        else set()
    )
    ai_lesson_ids = set(
        db.scalars(
            select(AiConversation.lesson_id).where(
                AiConversation.lesson_id.in_(lesson_by_id)
            )
        ).all()
    )
    path_lesson_ids = set(
        db.scalars(
            select(PathNode.lesson_id).where(
                PathNode.lesson_id.in_(lesson_by_id.keys()),
            )
        ).all()
    )

    affected: list[str] = []
    for lesson in stale_lessons:
        has_srs_cards = any(word.id in referenced_word_ids for word in lesson.words)
        has_attempts = lesson.id in attempt_lesson_ids or any(
            word.id in attempt_word_ids for word in lesson.words
        )
        has_ai_conversations = lesson.id in ai_lesson_ids
        if (
            has_srs_cards
            or has_attempts
            or has_ai_conversations
            or lesson.id in path_lesson_ids
        ):
            dependencies: list[str] = []
            if has_srs_cards:
                dependencies.append("thẻ SRS")
            if has_attempts:
                dependencies.append("lượt luyện phát âm")
            if has_ai_conversations:
                dependencies.append("hội thoại AI")
            if lesson.id in path_lesson_ids:
                dependencies.append("node lộ trình")
            affected.append(f"{lesson.code} ({', '.join(dependencies)})")

    if affected:
        raise ValueError(
            "Không thể xóa bài học đang có dữ liệu phụ thuộc: "
            f"{', '.join(sorted(affected))}. Hãy giữ bài trong dữ liệu hoặc "
            "xử lý dữ liệu phụ thuộc trước khi nạp lại."
        )


def _validate_word_code_remaps(
    db: Session,
    specs: list[LessonContent],
    remaps: dict[tuple[str, str], str],
    lesson_code_remaps: dict[str, str] | None = None,
) -> None:
    specs_by_code = {spec.id: spec for spec in specs}
    new_to_old = {
        new_code: old_code for old_code, new_code in (lesson_code_remaps or {}).items()
    }
    destinations: set[tuple[str, str]] = set()

    for (lesson_code, old_code), new_code in remaps.items():
        spec = specs_by_code.get(lesson_code)
        if spec is None:
            raise ValueError(
                f"Không thể đổi mã từ '{lesson_code}/{old_code}': "
                "bài đích không có trong dữ liệu hiện tại."
            )
        if old_code == new_code:
            raise ValueError(
                f"Mã từ cũ và mới phải khác nhau: '{lesson_code}/{old_code}'."
            )
        if old_code in {word.id for word in spec.vocabulary}:
            raise ValueError(
                f"Không thể remap vì mã từ cũ '{lesson_code}/{old_code}' "
                "vẫn còn trong JSON."
            )
        destination = (lesson_code, new_code)
        if destination in destinations:
            raise ValueError(
                f"Nhiều remap cùng trỏ tới '{lesson_code}/{new_code}'."
            )
        destinations.add(destination)
        if new_code not in {word.id for word in spec.vocabulary}:
            raise ValueError(
                f"Mã từ mới '{lesson_code}/{new_code}' không có trong JSON bài học."
            )

        source_lesson_code = new_to_old.get(lesson_code, lesson_code)
        source_word = db.scalar(
            select(Word)
            .join(Lesson, Word.lesson_id == Lesson.id)
            .where(Lesson.code == source_lesson_code, Word.code == old_code)
        )
        if source_word is None:
            raise ValueError(
                f"Không tìm thấy mã từ cũ '{lesson_code}/{old_code}' trong CSDL."
            )
        target_word = db.scalar(
            select(Word).where(
                Word.lesson_id == source_word.lesson_id,
                Word.code == new_code,
            )
        )
        if target_word is not None:
            raise ValueError(
                f"Mã từ mới '{lesson_code}/{new_code}' đã tồn tại trong CSDL."
            )


def _apply_word_code_remaps(
    db: Session,
    remaps: dict[tuple[str, str], str],
) -> None:
    for (lesson_code, old_code), new_code in remaps.items():
        word = db.scalar(
            select(Word)
            .join(Lesson, Word.lesson_id == Lesson.id)
            .where(Lesson.code == lesson_code, Word.code == old_code)
        )
        if word is None:
            raise ValueError(
                f"Không thể áp dụng remap '{lesson_code}/{old_code}={new_code}': "
                "không tìm thấy từ cũ."
            )
        word.code = new_code
    if remaps:
        db.flush()


def _validate_lesson_code_remaps(
    db: Session,
    specs: list[LessonContent],
    remaps: dict[str, str],
) -> None:
    spec_codes = {spec.id for spec in specs}
    destinations: set[str] = set()

    for old_code, new_code in remaps.items():
        if old_code == new_code:
            raise ValueError(f"Mã bài cũ và mới phải khác nhau: '{old_code}'.")
        if old_code in spec_codes:
            raise ValueError(
                f"Không thể remap vì mã bài cũ '{old_code}' vẫn còn trong JSON."
            )
        if new_code not in spec_codes:
            raise ValueError(f"Mã bài mới '{new_code}' không có trong JSON bài học.")
        if new_code in destinations:
            raise ValueError(f"Nhiều remap cùng trỏ tới mã bài '{new_code}'.")
        destinations.add(new_code)

        if db.scalar(select(Lesson).where(Lesson.code == old_code)) is None:
            raise ValueError(f"Không tìm thấy mã bài cũ '{old_code}' trong CSDL.")
        if db.scalar(select(Lesson).where(Lesson.code == new_code)) is not None:
            raise ValueError(f"Mã bài mới '{new_code}' đã tồn tại trong CSDL.")


def _apply_lesson_code_remaps(db: Session, remaps: dict[str, str]) -> None:
    for old_code, new_code in remaps.items():
        lesson = db.scalar(select(Lesson).where(Lesson.code == old_code))
        if lesson is None:
            raise ValueError(
                f"Không thể áp dụng remap '{old_code}={new_code}': "
                "không tìm thấy bài cũ."
            )
        lesson.code = new_code
        db.execute(
            update(LearningEvent)
            .where(
                LearningEvent.type.in_(
                    (EventType.LESSON_COMPLETED, EventType.QUIZ_COMPLETED)
                ),
                LearningEvent.ref_id == old_code,
            )
            .values(ref_id=new_code)
        )
    if remaps:
        db.flush()


def _validate_safe_word_removals(
    db: Session,
    specs: list[LessonContent],
    remaps: dict[tuple[str, str], str],
    lesson_code_remaps: dict[str, str] | None = None,
) -> None:
    specs_by_code = {spec.id: spec for spec in specs}
    old_to_new = lesson_code_remaps or {}
    lesson_codes = list(specs_by_code) + list(old_to_new)
    if not lesson_codes:
        return

    existing_lessons = db.scalars(
        select(Lesson)
        .where(Lesson.code.in_(lesson_codes))
        .options(selectinload(Lesson.words))
    ).all()
    stale_words: dict[int, tuple[str, str]] = {}
    for lesson in existing_lessons:
        spec_code = old_to_new.get(lesson.code, lesson.code)
        spec = specs_by_code.get(spec_code)
        if spec is None:
            continue
        wanted_codes = {word.id for word in spec.vocabulary}
        wanted_codes.update(
            old_code
            for (lesson_code, old_code) in remaps
            if lesson_code == spec_code
        )
        for word in lesson.words:
            if word.code not in wanted_codes:
                stale_words[word.id] = (lesson.code, word.code)

    if not stale_words:
        return

    referenced_ids = set(
        db.scalars(
            select(SrsCard.word_id).where(SrsCard.word_id.in_(stale_words))
        ).all()
    )
    attempt_word_ids = set(
        db.scalars(
            select(Attempt.word_id).where(Attempt.word_id.in_(stale_words))
        ).all()
    )
    if referenced_ids:
        affected = sorted(
            f"{lesson_code}/{word_code}"
            for word_id, (lesson_code, word_code) in stale_words.items()
            if word_id in referenced_ids
        )
        raise ValueError(
            "Không thể xóa từ đang có thẻ SRS vì sẽ làm mất lịch ôn: "
            f"{', '.join(affected)}. Hãy giữ các từ này trong JSON hoặc xử lý "
            "thẻ SRS riêng hoặc dùng --remap-word-code trước khi nạp lại nội dung."
        )
    if attempt_word_ids:
        affected = sorted(
            f"{lesson_code}/{word_code}"
            for word_id, (lesson_code, word_code) in stale_words.items()
            if word_id in attempt_word_ids
        )
        raise ValueError(
            "Không thể xóa từ đang được tham chiếu bởi lượt luyện phát âm: "
            f"{', '.join(affected)}. Hãy giữ từ trong JSON hoặc dùng "
            "--remap-word-code để giữ nguyên liên kết."
        )


def load_content(
    db: Session,
    data_dir: Path = DATA_DIR,
    word_code_remaps: dict[tuple[str, str], str] | None = None,
    *,
    lesson_code_remaps: dict[str, str] | None = None,
    prune_lessons: bool = False,
) -> list[Lesson]:
    """Synchronize courses, lessons, and words with the validated lesson JSON snapshot."""
    specs = read_lesson_files(data_dir)
    word_remaps = word_code_remaps or {}
    lesson_remaps = lesson_code_remaps or {}
    _validate_lesson_code_remaps(db, specs, lesson_remaps)
    _validate_word_code_remaps(db, specs, word_remaps, lesson_remaps)
    _validate_safe_word_removals(db, specs, word_remaps, lesson_remaps)
    stale_lessons = _stale_lessons(db, specs, set(lesson_remaps))
    if stale_lessons and not prune_lessons:
        stale_codes = ", ".join(sorted(lesson.code for lesson in stale_lessons))
        raise ValueError(
            "Snapshot không còn các bài học "
            f"{stale_codes}; không xóa tự động. Hãy xác nhận --data-dir; nếu "
            "đổi mã bài, dùng --remap-lesson-code OLD=NEW. Chỉ dùng "
            "--prune-lessons nếu thực sự muốn xóa."
        )
    _validate_safe_lesson_removals(db, stale_lessons)
    _apply_lesson_code_remaps(db, lesson_remaps)
    _apply_word_code_remaps(db, word_remaps)
    for lesson in stale_lessons:
        db.delete(lesson)
    if stale_lessons:
        db.flush()

    topics_by_level = _topics_by_level(specs)
    courses: dict[str, Course] = {}
    lessons: list[Lesson] = []

    for spec in specs:
        course = courses.get(spec.level)
        if course is None:
            course = _upsert_course(db, spec.level, topics_by_level.get(spec.level, []))
            courses[spec.level] = course
        lessons.append(_upsert_lesson(db, course, spec))

    db.flush()
    return lessons


def _parse_word_code_remaps(values: list[str]) -> dict[tuple[str, str], str]:
    remaps: dict[tuple[str, str], str] = {}
    for value in values:
        source, separator, new_code = value.partition("=")
        lesson_code, source_separator, old_code = source.partition(":")
        if (
            not separator
            or not source_separator
            or not lesson_code
            or not old_code
            or not new_code
        ):
            raise ValueError(
                "Remap không hợp lệ. Dùng định dạng "
                "LESSON_CODE:OLD_WORD_CODE=NEW_WORD_CODE."
            )
        key = (lesson_code, old_code)
        if key in remaps:
            raise ValueError(
                f"Remap cho '{lesson_code}/{old_code}' bị khai báo nhiều lần."
            )
        remaps[key] = new_code
    return remaps


def _parse_lesson_code_remaps(values: list[str]) -> dict[str, str]:
    remaps: dict[str, str] = {}
    for value in values:
        old_code, separator, new_code = value.partition("=")
        if not separator or not old_code or not new_code:
            raise ValueError(
                "Remap không hợp lệ. Dùng định dạng OLD_LESSON_CODE=NEW_LESSON_CODE."
            )
        if old_code in remaps:
            raise ValueError(f"Remap cho mã bài '{old_code}' bị khai báo nhiều lần.")
        remaps[old_code] = new_code
    return remaps


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Nạp nội dung bài học từ file JSON.")
    parser.add_argument("--data-dir", type=Path, default=DATA_DIR)
    parser.add_argument(
        "--prune-lessons",
        action="store_true",
        help="Cho phép xóa bài cũ sau khi kiểm tra các dữ liệu phụ thuộc.",
    )
    parser.add_argument(
        "--remap-lesson-code",
        action="append",
        default=[],
        metavar="OLD=NEW",
        help=(
            "Đổi mã bài nhưng giữ nguyên ID và dữ liệu liên quan. Sự kiện đang "
            "nằm trong hàng đợi offline của app có thể vẫn giữ mã cũ."
        ),
    )
    parser.add_argument(
        "--remap-word-code",
        action="append",
        default=[],
        metavar="LESSON:OLD=NEW",
        help=(
            "Đổi mã từ và giữ nguyên thẻ SRS, ví dụ "
            "--remap-word-code hsk1-greetings-01:ni-hao=nihao."
        ),
    )
    args = parser.parse_args(argv)

    try:
        lesson_remaps = _parse_lesson_code_remaps(args.remap_lesson_code)
        remaps = _parse_word_code_remaps(args.remap_word_code)
        with get_session_factory()() as db:
            lessons = load_content(
                db,
                args.data_dir,
                word_code_remaps=remaps,
                lesson_code_remaps=lesson_remaps,
                prune_lessons=args.prune_lessons,
            )
            db.commit()
    except ValueError as exc:
        print(f"Lỗi kiểm tra dữ liệu bài học: {exc}", file=sys.stderr)
        return 1

    word_count = sum(len(lesson.words) for lesson in lessons)
    print(f"Đã nạp {len(lessons)} bài học ({word_count} từ vựng) từ {args.data_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
