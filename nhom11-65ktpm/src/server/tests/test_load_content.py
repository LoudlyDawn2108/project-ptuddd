import json
import shutil
import uuid
from datetime import date, datetime, timezone
from pathlib import Path

import pytest
from sqlalchemy import func, select

from app.models.ai import AiConversation
from app.models.content import Course, Lesson, Word
from app.models.path import PathNode, PathStage
from app.models.practice import SrsCard
from app.models.progress import EventType, LearningEvent
from app.models.pronunciation import Attempt
from app.models.user import User
from scripts.load_content import (
    DATA_DIR,
    _default_data_dir,
    _parse_lesson_code_remaps,
    _parse_word_code_remaps,
    load_content,
    read_lesson_files,
)


def _copy_lessons(target: Path) -> Path:
    data_dir = target / "lessons"
    shutil.copytree(DATA_DIR, data_dir)
    return data_dir


def test_default_data_dir_uses_lessons_data_dir_environment(monkeypatch, tmp_path):
    monkeypatch.setenv("LESSONS_DATA_DIR", str(tmp_path))

    assert _default_data_dir() == tmp_path


def test_load_content_is_idempotent_and_updates_version_and_words(db_session, tmp_path):
    data_dir = _copy_lessons(tmp_path)
    expected_specs = read_lesson_files(data_dir)
    expected_levels = {spec.level for spec in expected_specs}

    first_load = load_content(db_session, data_dir)
    db_session.commit()
    initial_word_count = db_session.scalar(select(func.count()).select_from(Word))
    assert len(first_load) == len(expected_specs)
    assert db_session.scalar(select(func.count()).select_from(Course)) == len(expected_levels)

    target_file = data_dir / "hsk1" / "lesson-01.json"
    updated_json = json.loads(target_file.read_text(encoding="utf-8"))
    updated_json["contentVersion"] = 2
    updated_json["vocabulary"].pop()
    target_file.write_text(json.dumps(updated_json, ensure_ascii=False), encoding="utf-8")

    load_content(db_session, data_dir)
    db_session.commit()
    load_content(db_session, data_dir)
    db_session.commit()

    assert db_session.scalar(select(func.count()).select_from(Lesson)) == len(expected_specs)
    assert db_session.scalar(select(func.count()).select_from(Word)) == initial_word_count - 1
    assert (
        db_session.scalar(
            select(Lesson.content_version).where(Lesson.code == "hsk1-greetings-01")
        )
        == 2
    )
    assert (
        db_session.scalar(
            select(Lesson.content_version).where(Lesson.code == "hsk1-family-02")
        )
        == 1
    )


def test_load_content_refuses_to_delete_words_with_srs_cards(db_session, tmp_path):
    data_dir = _copy_lessons(tmp_path)
    lessons = load_content(db_session, data_dir)
    db_session.commit()

    lesson = lessons[0]
    target_file = next(
        path
        for path in data_dir.glob("**/lesson-*.json")
        if json.loads(path.read_text(encoding="utf-8"))["id"] == lesson.code
    )
    updated_json = json.loads(target_file.read_text(encoding="utf-8"))
    removed_code = updated_json["vocabulary"][-1]["id"]
    word = db_session.scalar(
        select(Word).where(Word.lesson_id == lesson.id, Word.code == removed_code)
    )
    assert word is not None

    user = User(email="srs@example.test", password_hash="hash", full_name="SRS user")
    db_session.add(user)
    db_session.flush()
    card = SrsCard(user_id=user.id, word_id=word.id, due_date=date.today())
    db_session.add(card)
    db_session.commit()

    updated_json["vocabulary"].pop()
    target_file.write_text(json.dumps(updated_json, ensure_ascii=False), encoding="utf-8")

    with pytest.raises(ValueError, match="Không thể xóa từ đang có thẻ SRS"):
        load_content(db_session, data_dir)

    assert db_session.scalar(select(func.count()).select_from(Word).where(Word.id == word.id)) == 1
    assert (
        db_session.scalar(
            select(func.count()).select_from(SrsCard).where(SrsCard.word_id == word.id)
        )
        == 1
    )


def test_load_content_refuses_to_remove_word_referenced_by_attempt(db_session, tmp_path):
    data_dir = _copy_lessons(tmp_path)
    lesson = load_content(db_session, data_dir)[0]
    word = lesson.words[0]
    user = User(email="word-attempt@example.test", password_hash="hash", full_name="Attempt")
    db_session.add(user)
    db_session.flush()
    attempt = Attempt(
        user_id=user.id,
        lesson_id=lesson.id,
        word_id=word.id,
        reference_text=word.hanzi,
        mode="offline",
        overall_score=80,
    )
    db_session.add(attempt)
    db_session.commit()

    target_file = next(
        path
        for path in data_dir.glob("**/lesson-*.json")
        if json.loads(path.read_text(encoding="utf-8"))["id"] == lesson.code
    )
    updated_json = json.loads(target_file.read_text(encoding="utf-8"))
    updated_json["vocabulary"] = [
        item for item in updated_json["vocabulary"] if item["id"] != word.code
    ]
    target_file.write_text(json.dumps(updated_json, ensure_ascii=False), encoding="utf-8")

    with pytest.raises(ValueError, match="tham chiếu bởi lượt luyện phát âm"):
        load_content(db_session, data_dir)

    assert db_session.get(Word, word.id) is not None
    assert db_session.get(Attempt, attempt.id).word_id == word.id


def test_load_content_requires_explicit_prune_for_stale_lessons(db_session, tmp_path):
    data_dir = _copy_lessons(tmp_path)
    lessons = load_content(db_session, data_dir)
    db_session.commit()
    removed = lessons[-1]
    target_file = next(
        path
        for path in data_dir.glob("**/lesson-*.json")
        if json.loads(path.read_text(encoding="utf-8"))["id"] == removed.code
    )
    target_file.unlink()

    with pytest.raises(ValueError, match="--prune-lessons"):
        load_content(db_session, data_dir)

    assert db_session.scalar(select(Lesson).where(Lesson.code == removed.code)) is not None

    load_content(db_session, data_dir, prune_lessons=True)
    db_session.commit()

    assert db_session.scalar(select(Lesson).where(Lesson.code == removed.code)) is None
    assert (
        db_session.scalar(
            select(func.count()).select_from(Word).where(Word.lesson_id == removed.id)
        )
        == 0
    )


def test_load_content_refuses_to_remove_lesson_with_srs_cards(db_session, tmp_path):
    data_dir = _copy_lessons(tmp_path)
    lessons = load_content(db_session, data_dir)
    db_session.commit()
    lesson = lessons[-1]
    word = db_session.scalar(select(Word).where(Word.lesson_id == lesson.id))
    assert word is not None
    user = User(email="lesson-srs@example.test", password_hash="hash", full_name="SRS user")
    db_session.add(user)
    db_session.flush()
    card = SrsCard(user_id=user.id, word_id=word.id, due_date=date.today())
    db_session.add(card)
    db_session.commit()

    target_file = next(
        path
        for path in data_dir.glob("**/lesson-*.json")
        if json.loads(path.read_text(encoding="utf-8"))["id"] == lesson.code
    )
    target_file.unlink()

    with pytest.raises(ValueError, match="Không thể xóa bài học đang có dữ liệu phụ thuộc"):
        load_content(db_session, data_dir, prune_lessons=True)

    assert db_session.scalar(select(Lesson).where(Lesson.id == lesson.id)) is not None
    assert db_session.scalar(select(SrsCard).where(SrsCard.id == card.id)) is not None


def test_load_content_refuses_to_remove_lesson_used_by_path_node(db_session, tmp_path):
    data_dir = _copy_lessons(tmp_path)
    lessons = load_content(db_session, data_dir)
    db_session.commit()
    lesson = lessons[-1]
    stage = PathStage(
        code="test-stage",
        order_index=1,
        title="Test stage",
        level="HSK2",
    )
    db_session.add(stage)
    db_session.flush()
    db_session.add(
        PathNode(
            stage_id=stage.id,
            lesson_id=lesson.id,
            order_index=1,
            node_type="lesson",
            title=lesson.title,
        )
    )
    db_session.commit()

    target_file = next(
        path
        for path in data_dir.glob("**/lesson-*.json")
        if json.loads(path.read_text(encoding="utf-8"))["id"] == lesson.code
    )
    target_file.unlink()

    with pytest.raises(ValueError, match="node lộ trình"):
        load_content(db_session, data_dir, prune_lessons=True)

    assert db_session.scalar(select(Lesson).where(Lesson.id == lesson.id)) is not None


def test_load_content_refuses_to_prune_lessons_referenced_by_attempts_or_ai(
    db_session, tmp_path
):
    data_dir = _copy_lessons(tmp_path)
    lessons = load_content(db_session, data_dir)
    db_session.commit()
    lesson = lessons[-1]
    word = lesson.words[0]
    user = User(email="lesson-history@example.test", password_hash="hash", full_name="History")
    db_session.add(user)
    db_session.flush()
    attempt = Attempt(
        user_id=user.id,
        lesson_id=lesson.id,
        word_id=word.id,
        reference_text=word.hanzi,
        mode="offline",
        overall_score=80,
    )
    conversation = AiConversation(
        user_id=user.id,
        lesson_id=lesson.id,
        model="test-model",
    )
    db_session.add_all([attempt, conversation])
    db_session.commit()

    target_file = next(
        path
        for path in data_dir.glob("**/lesson-*.json")
        if json.loads(path.read_text(encoding="utf-8"))["id"] == lesson.code
    )
    target_file.unlink()

    with pytest.raises(
        ValueError,
        match="lượt luyện phát âm.*hội thoại AI",
    ):
        load_content(db_session, data_dir, prune_lessons=True)

    assert db_session.scalar(select(Lesson).where(Lesson.id == lesson.id)) is not None
    assert db_session.scalar(select(Attempt).where(Attempt.id == attempt.id)).lesson_id == lesson.id
    assert (
        db_session.scalar(
            select(AiConversation).where(AiConversation.id == conversation.id)
        ).lesson_id
        == lesson.id
    )


def test_load_content_remaps_word_code_without_losing_srs_cards(db_session, tmp_path):
    data_dir = _copy_lessons(tmp_path)
    lessons = load_content(db_session, data_dir)
    db_session.commit()
    lesson = lessons[0]
    target_file = next(
        path
        for path in data_dir.glob("**/lesson-*.json")
        if json.loads(path.read_text(encoding="utf-8"))["id"] == lesson.code
    )
    updated_json = json.loads(target_file.read_text(encoding="utf-8"))
    word_spec = updated_json["vocabulary"][-1]
    old_code = word_spec["id"]
    new_code = f"{old_code}-renamed"
    word_spec["id"] = new_code
    target_file.write_text(json.dumps(updated_json, ensure_ascii=False), encoding="utf-8")

    word = db_session.scalar(
        select(Word).where(Word.lesson_id == lesson.id, Word.code == old_code)
    )
    assert word is not None
    user = User(email="remap-srs@example.test", password_hash="hash", full_name="SRS user")
    db_session.add(user)
    db_session.flush()
    card = SrsCard(user_id=user.id, word_id=word.id, due_date=date.today())
    db_session.add(card)
    db_session.commit()

    load_content(
        db_session,
        data_dir,
        word_code_remaps={(lesson.code, old_code): new_code},
    )
    db_session.commit()

    assert db_session.scalar(select(Word).where(Word.id == word.id)).code == new_code
    assert db_session.scalar(select(SrsCard).where(SrsCard.id == card.id)).word_id == word.id


def test_load_content_remaps_lesson_code_without_losing_references(db_session, tmp_path):
    data_dir = _copy_lessons(tmp_path)
    lessons = load_content(db_session, data_dir)
    db_session.commit()
    lesson = lessons[0]
    old_code = lesson.code
    new_code = f"{old_code}-renamed"
    target_file = next(
        path
        for path in data_dir.glob("**/lesson-*.json")
        if json.loads(path.read_text(encoding="utf-8"))["id"] == old_code
    )
    updated_json = json.loads(target_file.read_text(encoding="utf-8"))
    updated_json["id"] = new_code
    target_file.write_text(json.dumps(updated_json, ensure_ascii=False), encoding="utf-8")

    user = User(email="lesson-remap@example.test", password_hash="hash", full_name="Remap")
    db_session.add(user)
    db_session.flush()
    attempt = Attempt(
        user_id=user.id,
        lesson_id=lesson.id,
        word_id=lesson.words[0].id,
        reference_text=lesson.words[0].hanzi,
        mode="offline",
        overall_score=80,
    )
    db_session.add(attempt)
    event = LearningEvent(
        id=uuid.uuid4(),
        user_id=user.id,
        type=EventType.LESSON_COMPLETED,
        occurred_at=datetime.now(timezone.utc),
        xp=20,
        duration_sec=60,
        ref_id=old_code,
    )
    db_session.add(event)
    db_session.commit()

    load_content(
        db_session,
        data_dir,
        lesson_code_remaps={old_code: new_code},
    )
    db_session.commit()

    remapped = db_session.scalar(select(Lesson).where(Lesson.code == new_code))
    assert remapped.id == lesson.id
    assert db_session.scalar(select(Lesson).where(Lesson.code == old_code)) is None
    assert db_session.scalar(select(Attempt).where(Attempt.id == attempt.id)).lesson_id == lesson.id
    assert db_session.get(LearningEvent, event.id).ref_id == new_code


def test_load_content_rejects_lesson_remap_when_old_code_is_still_in_json(
    db_session, tmp_path
):
    data_dir = _copy_lessons(tmp_path)
    lessons = load_content(db_session, data_dir)
    db_session.commit()
    lesson = lessons[0]

    with pytest.raises(ValueError, match="mã bài cũ.*vẫn còn trong JSON"):
        load_content(
            db_session,
            data_dir,
            lesson_code_remaps={lesson.code: f"{lesson.code}-renamed"},
        )


def test_load_content_allows_swapping_lesson_order(db_session, tmp_path):
    data_dir = _copy_lessons(tmp_path)
    lessons = read_lesson_files(data_dir)
    same_level = [
        lesson for lesson in lessons if lesson.level == lessons[0].level
    ]
    first, second = same_level[:2]
    files = {
        json.loads(path.read_text(encoding="utf-8"))["id"]: path
        for path in data_dir.glob("**/lesson-*.json")
    }
    first_json = json.loads(files[first.id].read_text(encoding="utf-8"))
    second_json = json.loads(files[second.id].read_text(encoding="utf-8"))
    first_json["order"], second_json["order"] = second.order, first.order
    files[first.id].write_text(json.dumps(first_json, ensure_ascii=False), encoding="utf-8")
    files[second.id].write_text(json.dumps(second_json, ensure_ascii=False), encoding="utf-8")

    load_content(db_session, data_dir)

    assert (
        db_session.scalar(select(Lesson.order_index).where(Lesson.code == first.id))
        == second.order
    )
    assert (
        db_session.scalar(select(Lesson.order_index).where(Lesson.code == second.id))
        == first.order
    )


def test_parse_word_code_remap_argument():
    assert _parse_word_code_remaps(
        ["hsk1-greetings-01:ni-hao=nihao"]
    ) == {("hsk1-greetings-01", "ni-hao"): "nihao"}


def test_parse_lesson_code_remap_argument():
    assert _parse_lesson_code_remaps(["hsk1-old=hsk1-new"]) == {
        "hsk1-old": "hsk1-new"
    }


def test_load_content_rejects_word_remap_when_old_code_is_still_in_json(
    db_session, tmp_path
):
    data_dir = _copy_lessons(tmp_path)
    lessons = load_content(db_session, data_dir)
    db_session.commit()
    lesson = lessons[0]
    old_code = lesson.words[0].code
    updated_json_path = next(
        path
        for path in data_dir.glob("**/lesson-*.json")
        if json.loads(path.read_text(encoding="utf-8"))["id"] == lesson.code
    )
    updated_json = json.loads(updated_json_path.read_text(encoding="utf-8"))
    updated_json["vocabulary"].append(
        {**updated_json["vocabulary"][0], "id": f"{old_code}-renamed"}
    )
    updated_json_path.write_text(
        json.dumps(updated_json, ensure_ascii=False), encoding="utf-8"
    )

    with pytest.raises(ValueError, match="mã từ cũ.*vẫn còn trong JSON"):
        load_content(
            db_session,
            data_dir,
            word_code_remaps={(lesson.code, old_code): f"{old_code}-renamed"},
        )


def test_load_content_rejects_invalid_schema_before_database_changes(db_session, tmp_path):
    data_dir = _copy_lessons(tmp_path)
    invalid_file = data_dir / "hsk1" / "lesson-01.json"
    content = json.loads(invalid_file.read_text(encoding="utf-8"))
    content["vocabulary"][0]["meaningVi"] = ""
    invalid_file.write_text(json.dumps(content, ensure_ascii=False), encoding="utf-8")

    with pytest.raises(ValueError, match="dữ liệu bài học không hợp lệ"):
        load_content(db_session, data_dir)

    assert db_session.scalar(select(func.count()).select_from(Course)) == 0
    assert db_session.scalar(select(func.count()).select_from(Lesson)) == 0


def test_load_content_rejects_malformed_json_and_duplicates(db_session, tmp_path):
    data_dir = _copy_lessons(tmp_path)
    bad_json_file = data_dir / "hsk1" / "lesson-02.json"
    bad_json_file.write_text("{not valid json", encoding="utf-8")

    with pytest.raises(ValueError, match="không đọc được JSON"):
        load_content(db_session, data_dir)

    assert db_session.scalar(select(func.count()).select_from(Lesson)) == 0

    data_dir_dup = _copy_lessons(tmp_path / "dup")
    lesson_1 = json.loads((data_dir_dup / "hsk1" / "lesson-01.json").read_text(encoding="utf-8"))
    lesson_2_path = data_dir_dup / "hsk1" / "lesson-02.json"
    lesson_2 = json.loads(lesson_2_path.read_text(encoding="utf-8"))
    lesson_2["id"] = lesson_1["id"]
    lesson_2_path.write_text(json.dumps(lesson_2, ensure_ascii=False), encoding="utf-8")

    with pytest.raises(ValueError, match="bị trùng"):
        load_content(db_session, data_dir_dup)

    assert db_session.scalar(select(func.count()).select_from(Lesson)) == 0
