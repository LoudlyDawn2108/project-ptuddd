"""API Kiểm tra đầu vào (#30): chấm điểm, xếp cấp độ và mở khóa lộ trình."""

from __future__ import annotations

import json
import os
import uuid
from datetime import UTC, datetime
from functools import lru_cache
from pathlib import Path

from fastapi import APIRouter, HTTPException
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.api.deps import CurrentUser, DbSession
from app.models import EventType, PathNode, PathStage, User, UserPathProgress
from app.schemas.placement import (
    PlacementBreakdownOut,
    PlacementLevel,
    PlacementTestIn,
    PlacementTestOut,
    StartingNodeOut,
)
from app.services.path_logic import PASS_SCORE, stars_for_score
from app.services.progress import NewEvent, lock_user, record_events

router = APIRouter(prefix="/placement-test", tags=["placement"])


def _resolve_placement_quiz_path() -> Path:
    env_path = os.environ.get("PLACEMENT_QUIZ_PATH")
    if env_path:
        return Path(env_path)
    root = Path(__file__).resolve()
    candidates = [
        root.parents[5] / "data" / "quizzes" / "placement.json",
        root.parents[4] / "app" / "assets" / "data" / "quizzes" / "placement.json",
    ]
    for path in candidates:
        if path.is_file():
            return path
    return candidates[0]


@lru_cache(maxsize=1)
def _load_placement_questions() -> tuple[dict, ...]:
    path = _resolve_placement_quiz_path()
    if not path.is_file():
        raise RuntimeError(f"Không tìm thấy dữ liệu kiểm tra đầu vào tại {path}")
    payload = json.loads(path.read_text(encoding="utf-8"))
    questions = payload.get("questions", [])
    return tuple(questions)


def evaluate_level_from_breakdown(
    pinyin_correct: int,
    pinyin_total: int,
    hsk1_correct: int,
    hsk1_total: int,
    hsk2_correct: int,
    hsk2_total: int,
) -> PlacementLevel:
    total = pinyin_total + hsk1_total + hsk2_total
    correct = pinyin_correct + hsk1_correct + hsk2_correct
    if total <= 0:
        return "beginner"
    score_pct = (correct * 100.0) / total
    pinyin_ratio = pinyin_correct / pinyin_total if pinyin_total > 0 else 0.0
    hsk1_ratio = hsk1_correct / hsk1_total if hsk1_total > 0 else 0.0
    hsk2_ratio = hsk2_correct / hsk2_total if hsk2_total > 0 else 0.0

    if score_pct >= 73.0 and hsk1_ratio >= 0.6 and hsk2_ratio >= 0.6:
        return "HSK2"
    if score_pct >= 40.0 and (pinyin_ratio >= 0.6 or hsk1_ratio >= 0.6):
        return "HSK1"
    return "beginner"


def evaluate_level_from_score(score: float) -> PlacementLevel:
    if score >= 75.0:
        return "HSK2"
    if score >= 40.0:
        return "HSK1"
    return "beginner"


def _unlock_path_for_level(
    db: Session,
    user: User,
    assigned_level: PlacementLevel,
    *,
    now: datetime,
) -> tuple[int, StartingNodeOut | None]:
    nodes_with_stages = list(
        db.execute(
            select(PathNode, PathStage)
            .join(PathStage, PathNode.stage_id == PathStage.id)
            .order_by(PathStage.order_index, PathNode.order_index)
        ).all()
    )
    if not nodes_with_stages:
        return 0, None

    stage_by_node_id = {node.id: stage for node, stage in nodes_with_stages}

    prior_nodes: list[PathNode] = []
    target_node: PathNode | None = None

    if assigned_level == "beginner":
        target_node = nodes_with_stages[0][0]
    elif assigned_level == "HSK1":
        pinyin_nodes = [
            node for node, stage in nodes_with_stages if stage.level == "PINYIN"
        ]
        hsk1_lesson_nodes = [
            node
            for node, stage in nodes_with_stages
            if stage.level == "HSK1" and node.node_type == "lesson"
        ]
        skip_count = min(3, max(0, len(hsk1_lesson_nodes) - 1))
        prior_nodes = pinyin_nodes + hsk1_lesson_nodes[:skip_count]
        if hsk1_lesson_nodes:
            target_node = hsk1_lesson_nodes[skip_count]
        else:
            target_node = nodes_with_stages[0][0]
    else:  # HSK2
        prior_nodes = [
            node
            for node, stage in nodes_with_stages
            if stage.level in ("PINYIN", "HSK1")
        ]
        hsk2_nodes = [
            node for node, stage in nodes_with_stages if stage.level == "HSK2"
        ]
        if hsk2_nodes:
            target_node = hsk2_nodes[0]
        elif prior_nodes:
            target_node = prior_nodes[-1]
        else:
            target_node = nodes_with_stages[0][0]

    existing = {
        p.node_id: p
        for p in db.scalars(
            select(UserPathProgress).where(UserPathProgress.user_id == user.id)
        )
    }

    unlocked_count = 0
    prior_ids = {n.id for n in prior_nodes}

    for node in prior_nodes:
        row = existing.get(node.id)
        if row is None:
            row = UserPathProgress(
                user_id=user.id,
                node_id=node.id,
                status="completed",
                best_score=float(PASS_SCORE),
                stars=stars_for_score(float(PASS_SCORE)),
                attempts_count=0,
                unlocked_at=now,
                completed_at=now,
            )
            db.add(row)
            existing[node.id] = row
            unlocked_count += 1
        else:
            if row.status == "locked":
                unlocked_count += 1
            row.status = "completed"
            if row.best_score is None or row.best_score < PASS_SCORE:
                row.best_score = float(PASS_SCORE)
            row.stars = max(row.stars or 0, stars_for_score(row.best_score))
            if row.unlocked_at is None:
                row.unlocked_at = now
            if row.completed_at is None:
                row.completed_at = now

    if target_node is not None and target_node.id not in prior_ids:
        row = existing.get(target_node.id)
        if row is None:
            row = UserPathProgress(
                user_id=user.id,
                node_id=target_node.id,
                status="unlocked",
                best_score=None,
                stars=0,
                attempts_count=0,
                unlocked_at=now,
            )
            db.add(row)
            unlocked_count += 1
        elif row.status == "locked":
            row.status = "unlocked"
            if row.unlocked_at is None:
                row.unlocked_at = now
            unlocked_count += 1

    starting_out: StartingNodeOut | None = None
    if target_node is not None:
        stage = stage_by_node_id[target_node.id]
        starting_out = StartingNodeOut(
            id=target_node.id,
            title=target_node.title,
            order_index=target_node.order_index,
            node_type=target_node.node_type,
            lesson_id=target_node.lesson_id,
            stage_id=stage.id,
            stage_code=stage.code,
            stage_title=stage.title,
            stage_level=stage.level,
        )
    return unlocked_count, starting_out


@router.post(
    "",
    response_model=PlacementTestOut,
    summary="Nộp kết quả kiểm tra đầu vào, cập nhật trình độ và mở khóa lộ trình",
)
def submit_placement_test(
    body: PlacementTestIn,
    user: CurrentUser,
    db: DbSession,
) -> PlacementTestOut:
    correct_count: int | None = None
    total_questions: int | None = None
    breakdown_out: PlacementBreakdownOut | None = None

    if body.answers:
        questions = _load_placement_questions()
        by_id = {q["id"]: q for q in questions}
        seen_ids: set[str] = set()
        counts = {
            "PINYIN": [0, sum(1 for q in questions if q["level"] == "PINYIN")],
            "HSK1": [0, sum(1 for q in questions if q["level"] == "HSK1")],
            "HSK2": [0, sum(1 for q in questions if q["level"] == "HSK2")],
        }
        for ans in body.answers:
            q = by_id.get(ans.question_id)
            if q is None:
                raise HTTPException(
                    status_code=422,
                    detail=f"Không tìm thấy câu hỏi '{ans.question_id}'.",
                )
            if ans.question_id in seen_ids:
                raise HTTPException(
                    status_code=422,
                    detail=f"Câu hỏi '{ans.question_id}' bị gửi lặp lại.",
                )
            seen_ids.add(ans.question_id)
            if ans.selected_index == q["correctIndex"]:
                counts[q["level"]][0] += 1

        pinyin_c, pinyin_t = counts["PINYIN"]
        hsk1_c, hsk1_t = counts["HSK1"]
        hsk2_c, hsk2_t = counts["HSK2"]
        correct_count = pinyin_c + hsk1_c + hsk2_c
        total_questions = pinyin_t + hsk1_t + hsk2_t
        score = round((correct_count * 100.0) / total_questions, 1) if total_questions else 0.0
        breakdown_out = PlacementBreakdownOut(
            pinyin_correct=pinyin_c,
            pinyin_total=pinyin_t,
            hsk1_correct=hsk1_c,
            hsk1_total=hsk1_t,
            hsk2_correct=hsk2_c,
            hsk2_total=hsk2_t,
        )
        assigned_level = evaluate_level_from_breakdown(
            pinyin_c, pinyin_t, hsk1_c, hsk1_t, hsk2_c, hsk2_t
        )
    elif body.breakdown is not None:
        bd = body.breakdown
        correct_count = bd.pinyin_correct + bd.hsk1_correct + bd.hsk2_correct
        total_questions = bd.pinyin_total + bd.hsk1_total + bd.hsk2_total
        score = (
            round(float(body.score), 1)
            if body.score is not None
            else round((correct_count * 100.0) / total_questions, 1)
        )
        breakdown_out = PlacementBreakdownOut(
            pinyin_correct=bd.pinyin_correct,
            pinyin_total=bd.pinyin_total,
            hsk1_correct=bd.hsk1_correct,
            hsk1_total=bd.hsk1_total,
            hsk2_correct=bd.hsk2_correct,
            hsk2_total=bd.hsk2_total,
        )
        assigned_level = evaluate_level_from_breakdown(
            bd.pinyin_correct,
            bd.pinyin_total,
            bd.hsk1_correct,
            bd.hsk1_total,
            bd.hsk2_correct,
            bd.hsk2_total,
        )
    else:
        score = round(float(body.score or 0.0), 1)
        assigned_level = evaluate_level_from_score(score)

    now = datetime.now(UTC)
    # App gửi sự kiện này qua cả /events gần như cùng lúc: xử lý lần lượt để không mất kết quả.
    lock_user(db, user)
    user.level = assigned_level
    user.placement_done = True

    unlocked_count, starting_node = _unlock_path_for_level(
        db, user, assigned_level, now=now
    )

    event_data: dict[str, object] = {"level": assigned_level}
    if breakdown_out is not None:
        event_data["breakdown"] = breakdown_out.model_dump()

    record_events(
        db,
        user,
        [
            NewEvent(
                id=body.event_id or uuid.uuid4(),
                type=EventType.PLACEMENT_COMPLETED,
                occurred_at=now,
                xp=0,
                duration_sec=body.duration_sec,
                score=score,
                data=event_data,
            )
        ],
    )
    db.commit()

    return PlacementTestOut(
        assigned_level=assigned_level,
        score=score,
        correct_count=correct_count,
        total_questions=total_questions,
        breakdown=breakdown_out,
        unlocked_count=unlocked_count,
        placement_done=user.placement_done,
        starting_node=starting_node,
    )
