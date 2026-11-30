from contextlib import nullcontext

import pytest
from sqlalchemy import func, select

import scripts.seed_dev as seed_dev
from app.models.content import Lesson
from app.models.path import PathNode, PathStage, UserPathProgress
from app.models.practice import SrsCard, Streak
from app.models.progress import LearningEvent
from app.models.user import User
from scripts.seed_dev import (
    DEMO_USERS,
    _lesson_specs,
    reset_demo_state,
    seed_content,
    seed_path,
    seed_users,
)


def _seed(db, reset=False):
    if reset:
        reset_demo_state(db)
    lessons = seed_content(db)
    nodes = seed_path(db, lessons)
    seed_users(db, lessons, nodes, reset=False)
    db.commit()


def test_seed_is_idempotent_and_demo_user_can_log_in(db_session, client):
    _seed(db_session)
    _seed(db_session)

    assert db_session.scalar(select(func.count()).select_from(Lesson)) == len(_lesson_specs())
    assert db_session.scalar(select(func.count()).select_from(User)) == len(DEMO_USERS)
    first = db_session.scalar(select(Lesson).order_by(Lesson.order_index))
    assert first.ai_scenario["openingLine"] and first.grammar_points and first.words

    res = client.post("/api/auth/login", json={"email": "demo@chailish.dev", "password": "Demo12345"})
    assert res.status_code == 200


def test_seed_reset_recreates_learning_data(db_session):
    _seed(db_session)
    reset_demo_state(db_session)
    db_session.flush()
    lessons = seed_content(db_session)
    nodes = seed_path(db_session, lessons)
    seed_users(db_session, lessons, nodes, reset=False)
    db_session.commit()
    assert db_session.scalar(select(func.count()).select_from(SrsCard)) == 14


def test_reset_removes_demo_srs_progress_and_path_before_sync(db_session):
    _seed(db_session)
    reset_demo_state(db_session)

    assert db_session.scalar(select(func.count()).select_from(User)) == 0
    assert db_session.scalar(select(func.count()).select_from(SrsCard)) == 0
    assert db_session.scalar(select(func.count()).select_from(UserPathProgress)) == 0
    assert (
        db_session.scalar(
            select(func.count())
            .select_from(PathStage)
            .where(PathStage.code.in_(("hsk1-stage-1", "hsk2-stage-2")))
        )
        == 0
    )


def test_reset_preserves_shared_path_when_another_user_has_progress(db_session):
    _seed(db_session)
    node = db_session.scalar(select(PathNode).order_by(PathNode.order_index))
    other_user = User(
        email="other@example.test",
        password_hash="hash",
        full_name="Other user",
    )
    db_session.add(other_user)
    db_session.flush()
    db_session.add(
        UserPathProgress(
            user_id=other_user.id,
            node_id=node.id,
            status="completed",
            best_score=90,
            stars=3,
        )
    )
    db_session.commit()

    with pytest.raises(ValueError, match="người dùng khác còn tiến độ"):
        reset_demo_state(db_session)

    assert db_session.scalar(select(User).where(User.email == "demo@chailish.dev"))
    assert db_session.scalar(select(User).where(User.email == other_user.email))
    assert db_session.scalar(select(PathNode).where(PathNode.id == node.id))
    assert db_session.scalar(select(func.count()).select_from(SrsCard)) > 0


def test_main_reports_loader_value_error_without_traceback(
    db_session, monkeypatch, capsys
):
    monkeypatch.setattr(
        seed_dev,
        "get_session_factory",
        lambda: lambda: nullcontext(db_session),
    )
    monkeypatch.setattr(
        seed_dev,
        "seed_content",
        lambda *_args, **_kwargs: (_ for _ in ()).throw(
            ValueError("dữ liệu demo không hợp lệ")
        ),
    )

    assert seed_dev.main([]) == 1
    output = capsys.readouterr()
    assert "Lỗi nạp dữ liệu mẫu: dữ liệu demo không hợp lệ" in output.err
    assert "Traceback" not in output.err


def test_main_reset_clears_demo_dependents_before_content_sync(
    db_session, monkeypatch, capsys
):
    _seed(db_session)
    monkeypatch.setattr(
        seed_dev,
        "get_session_factory",
        lambda: lambda: nullcontext(db_session),
    )

    def fail_after_check(db, *, prune_lessons):
        assert prune_lessons is False
        assert db.scalar(select(func.count()).select_from(SrsCard)) == 0
        assert db.scalar(select(func.count()).select_from(UserPathProgress)) == 0
        assert (
            db.scalar(
                select(func.count())
                .select_from(PathStage)
                .where(PathStage.code.in_(("hsk1-stage-1", "hsk2-stage-2")))
            )
            == 0
        )
        raise ValueError("stop after verifying reset order")

    monkeypatch.setattr(seed_dev, "seed_content", fail_after_check)

    assert seed_dev.main(["--reset"]) == 1
    assert "stop after verifying reset order" in capsys.readouterr().err


def test_seed_builds_hsk1_and_hsk2_stages_with_stage_tests(db_session):
    lessons = seed_content(db_session)
    hsk2 = next(lesson for lesson in lessons if lesson.code == "hsk2-family-01")
    assert hsk2.course.code == "HSK2"
    assert all(word.hsk_level == 2 for word in hsk2.words)

    nodes = seed_path(db_session, lessons)
    stage1 = db_session.scalar(select(PathStage).where(PathStage.code == "hsk1-stage-1"))
    stage2 = db_session.scalar(select(PathStage).where(PathStage.code == "hsk2-stage-2"))
    assert stage1 is not None and stage1.title == "HSK 1 - Khởi động"
    assert stage2 is not None and stage2.title == "HSK 2 - Nâng cao"

    stage1_nodes = sorted(stage1.nodes, key=lambda n: n.order_index)
    stage2_nodes = sorted(stage2.nodes, key=lambda n: n.order_index)
    assert len(nodes) == len(stage1_nodes) + len(stage2_nodes) == 32

    stage1_lessons = [db_session.get(Lesson, n.lesson_id) for n in stage1_nodes[:-1]]
    stage2_lessons = [db_session.get(Lesson, n.lesson_id) for n in stage2_nodes[:-1]]
    assert len(stage1_lessons) == 15
    assert len(stage2_lessons) == 15
    assert all(lesson.course.code == "HSK1" for lesson in stage1_lessons)
    assert all(lesson.course.code == "HSK2" for lesson in stage2_lessons)
    assert stage1_nodes[-1].node_type == "stage_test"
    assert stage1_nodes[-1].lesson_id is None
    assert stage1_nodes[-1].xp_reward == 50
    assert stage2_nodes[-1].node_type == "stage_test"
    assert stage2_nodes[-1].lesson_id is None
    assert stage2_nodes[-1].xp_reward == 50


def test_seed_course_descriptions_reflect_each_groups_topics(db_session):
    lessons = seed_content(db_session)
    descriptions = {}
    for level in ("HSK1", "HSK2"):
        level_lessons = [lesson for lesson in lessons if lesson.course.code == level]
        description = level_lessons[0].course.description
        assert description.startswith("Từ vựng sơ cấp theo chủ đề:")
        assert all(lesson.topic in description for lesson in level_lessons if lesson.topic)
        descriptions[level] = description

    assert descriptions["HSK1"] != descriptions["HSK2"]


def test_seed_creates_progress_for_every_path_node(db_session):
    _seed(db_session, reset=True)
    demo = db_session.scalar(select(User).where(User.email == "demo@chailish.dev"))
    nodes = db_session.scalars(
        select(PathNode)
        .join(PathStage, PathNode.stage_id == PathStage.id)
        .order_by(PathStage.order_index, PathNode.order_index)
    ).all()
    progress = db_session.scalars(
        select(UserPathProgress).where(UserPathProgress.user_id == demo.id)
    ).all()
    progress_by_node = {item.node_id: item for item in progress}

    assert len(progress_by_node) == len(nodes) == 32
    assert progress_by_node[nodes[0].id].status == "completed"
    # demo_events emits a passing lesson_completed event for lessons[1], promoting nodes[1]
    assert progress_by_node[nodes[1].id].status == "completed"
    assert all(progress_by_node[node.id].status == "locked" for node in nodes[2:])


def test_seed_generates_30_days_of_events_once(db_session):
    _seed(db_session)
    count = db_session.scalar(select(func.count()).select_from(LearningEvent))
    _seed(db_session)
    assert count > 100
    assert db_session.scalar(select(func.count()).select_from(LearningEvent)) == count
    demo = db_session.scalar(select(User).where(User.email == "demo@chailish.dev"))
    assert demo.xp_total > 0
    assert db_session.get(Streak, demo.id).current_streak >= 5


def test_reset_preserves_hsk2_stage_when_another_user_has_progress(db_session):
    _seed(db_session)
    hsk2_stage = db_session.scalar(select(PathStage).where(PathStage.code == "hsk2-stage-2"))
    hsk2_node = db_session.scalar(
        select(PathNode).where(PathNode.stage_id == hsk2_stage.id).order_by(PathNode.order_index)
    )
    other_user = User(
        email="other-hsk2@example.test",
        password_hash="hash",
        full_name="Other HSK2 user",
    )
    db_session.add(other_user)
    db_session.flush()
    db_session.add(
        UserPathProgress(
            user_id=other_user.id,
            node_id=hsk2_node.id,
            status="completed",
            best_score=90,
            stars=3,
        )
    )
    db_session.commit()

    with pytest.raises(ValueError, match="người dùng khác còn tiến độ"):
        reset_demo_state(db_session)

    assert db_session.scalar(select(PathStage).where(PathStage.code == "hsk2-stage-2")) is not None


def test_seed_path_skips_hsk2_stage_when_no_hsk2_lessons(db_session):
    lessons = [lesson for lesson in seed_content(db_session) if lesson.course.code == "HSK1"]
    nodes = seed_path(db_session, lessons)

    assert len(nodes) == 16
    assert db_session.scalar(select(PathStage).where(PathStage.code == "hsk1-stage-1")) is not None
    assert db_session.scalar(select(PathStage).where(PathStage.code == "hsk2-stage-2")) is None
