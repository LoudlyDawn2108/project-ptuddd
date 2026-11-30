"""Nạp dữ liệu mẫu cho môi trường DEV để cả nhóm test nhanh.

    cd nhom11-65ktpm/src/server
    python -m scripts.seed_dev            # tạo/cập nhật dữ liệu mẫu (chạy lại nhiều lần vẫn an toàn)
    python -m scripts.seed_dev --reset    # xóa tài khoản demo rồi tạo lại dữ liệu học tập từ đầu
    python -m scripts.seed_dev --reset --prune-lessons
        # cho phép xóa bài cũ sau khi kiểm tra phụ thuộc

Dữ liệu tạo ra:
- Các khóa học và bài học được nạp, kiểm định từ `data/lessons/<cấp>/lesson-*.json`.
- Lộ trình HSK1 (`hsk1-stage-1`) và HSK2 (`hsk2-stage-2`) gồm các bài học theo chặng và bài kiểm tra cuối chặng.
- Tài khoản demo (xem DEMO_USERS) kèm tiến độ lộ trình, thẻ flashcard đến hạn hôm nay
  và 30 ngày sự kiện học tập giả (`learning_events`), từ đó tự tính thống kê ngày,
  streak và XP như dữ liệu thật.

Nội dung bài học được nạp bởi `scripts.load_content`; script này tạo thêm dữ liệu demo
và luôn từ chối chạy ở production.
"""

from __future__ import annotations

import argparse
import random
import sys
import uuid
from datetime import date, datetime, timedelta, timezone
from zoneinfo import ZoneInfo

from sqlalchemy import delete, func, select
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.security import hash_password
from app.db.session import get_session_factory
from app.models.content import Lesson
from app.models.path import PathNode, PathStage, UserPathProgress
from app.models.practice import SrsCard
from app.models.progress import EventType
from app.models.user import User
from app.services.progress import NewEvent, record_events
from scripts.load_content import DATA_DIR, load_content, read_lesson_files

DEMO_USERS = [
    # Tài khoản chính: đã học xong bài 1, đang học bài 2.
    {"email": "demo@chailish.dev", "password": "Demo12345", "full_name": "Học viên Demo",
     "display_name": "Demo", "level": "HSK1", "xp_total": 0, "with_progress": True},
    # Tài khoản mới tinh để test luồng người dùng lần đầu.
    {"email": "new@chailish.dev", "password": "Demo12345", "full_name": "Người dùng mới",
     "display_name": "Newbie", "level": "beginner", "xp_total": 0, "with_progress": False},
    # Học viên mẫu cho bảng xếp hạng tuần (không tạo SrsCard / PathProgress để giữ sạch dữ liệu học tập).
    {"email": "leaderboard-01@chailish.dev", "password": "Demo12345", "full_name": "Nguyễn Minh Anh",
     "display_name": "Minh Anh", "avatar_url": "preset:dragon", "level": "HSK2", "xp_total": 0,
     "with_progress": False, "leaderboard_weekly_xp": 540},
    {"email": "leaderboard-02@chailish.dev", "password": "Demo12345", "full_name": "Trần Hoàng Nam",
     "display_name": "Hoàng Nam", "avatar_url": "preset:panda", "level": "HSK2", "xp_total": 0,
     "with_progress": False, "leaderboard_weekly_xp": 465},
    {"email": "leaderboard-03@chailish.dev", "password": "Demo12345", "full_name": "Lê Thảo Vy",
     "display_name": "Thảo Vy", "avatar_url": "preset:lotus", "level": "HSK1", "xp_total": 0,
     "with_progress": False, "leaderboard_weekly_xp": 390},
    {"email": "leaderboard-04@chailish.dev", "password": "Demo12345", "full_name": "Phạm Quốc Bảo",
     "display_name": "Quốc Bảo", "avatar_url": "preset:tea", "level": "HSK1", "xp_total": 0,
     "with_progress": False, "leaderboard_weekly_xp": 310},
    {"email": "leaderboard-05@chailish.dev", "password": "Demo12345", "full_name": "Vũ Khánh Linh",
     "display_name": "Khánh Linh", "avatar_url": "preset:sky", "level": "HSK1", "xp_total": 0,
     "with_progress": False, "leaderboard_weekly_xp": 225},
    {"email": "leaderboard-06@chailish.dev", "password": "Demo12345", "full_name": "Đặng Tuấn Kiệt",
     "display_name": "Tuấn Kiệt", "avatar_url": "preset:star", "level": "beginner", "xp_total": 0,
     "with_progress": False, "leaderboard_weekly_xp": 140},
    {"email": "leaderboard-07@chailish.dev", "password": "Demo12345", "full_name": "Bùi Ngọc Hân",
     "display_name": "Ngọc Hân", "avatar_url": None, "level": "beginner", "xp_total": 0,
     "with_progress": False, "leaderboard_weekly_xp": 75},
]

def _lesson_specs():
    """Đọc và kiểm định toàn bộ bài học qua bộ nạp chính thức."""
    return read_lesson_files(DATA_DIR)


def seed_content(db: Session, *, prune_lessons: bool = False) -> list[Lesson]:
    """Dùng chung hàm nạp và kiểm định dữ liệu chính thức từ scripts/load_content.py."""
    return load_content(db, prune_lessons=prune_lessons)


SHARED_STAGE_CODES = ("hsk1-stage-1", "hsk2-stage-2")


def reset_demo_state(db: Session) -> None:
    """Remove demo-owned data and its shared path only when no other user depends on it."""
    demo_emails = [spec["email"] for spec in DEMO_USERS]
    stages = list(
        db.scalars(select(PathStage).where(PathStage.code.in_(SHARED_STAGE_CODES)))
    )
    if stages:
        node_ids = select(PathNode.id).where(
            PathNode.stage_id.in_([stage.id for stage in stages])
        )
        has_other_user_progress = db.scalar(
            select(func.count())
            .select_from(UserPathProgress)
            .join(User, UserPathProgress.user_id == User.id)
            .where(
                UserPathProgress.node_id.in_(node_ids),
                User.email.not_in(demo_emails),
            )
        )
        if has_other_user_progress:
            raise ValueError(
                "Không thể --reset lộ trình demo vì người dùng khác còn tiến độ trên "
                "lộ trình học; không xóa dữ liệu lộ trình dùng chung."
            )

    db.execute(delete(User).where(User.email.in_(demo_emails)))
    for stage in stages:
        db.delete(stage)
    db.flush()


def _seed_stage(
    db: Session,
    *,
    code: str,
    order_index: int,
    title: str,
    description: str,
    level: str,
    stage_lessons: list[Lesson],
) -> list[PathNode]:
    stage = db.scalar(select(PathStage).where(PathStage.code == code))
    if stage is None:
        stage = PathStage(code=code)
        db.add(stage)
    stage.order_index = order_index
    stage.title = title
    stage.description = description
    stage.level = level
    stage.pass_score = 70
    db.flush()

    ordered_lessons = sorted(
        stage_lessons,
        key=lambda lesson: (lesson.order_index, lesson.code),
    )
    wanted = [
        (i + 1, "lesson", lesson.title, lesson.id)
        for i, lesson in enumerate(ordered_lessons)
    ]
    wanted.append((len(ordered_lessons) + 1, "stage_test", "Kiểm tra cuối chặng", None))
    by_order = {n.order_index: n for n in stage.nodes}
    nodes: list[PathNode] = []
    for order, node_type, node_title, lesson_id in wanted:
        node = by_order.get(order)
        if node is None:
            node = PathNode(order_index=order)
            stage.nodes.append(node)
        node.node_type = node_type
        node.title = node_title
        node.lesson_id = lesson_id
        node.xp_reward = 50 if node_type == "stage_test" else 20
        nodes.append(node)
    db.flush()
    return nodes


def seed_path(db: Session, lessons: list[Lesson]) -> list[PathNode]:
    hsk1_lessons = [lesson for lesson in lessons if lesson.course.code == "HSK1"]
    nodes = _seed_stage(
        db,
        code="hsk1-stage-1",
        order_index=1,
        title="HSK 1 - Khởi động",
        description="Các bài học HSK1 theo chủ đề và bài kiểm tra cuối chặng.",
        level="HSK1",
        stage_lessons=hsk1_lessons,
    )

    hsk2_lessons = [lesson for lesson in lessons if lesson.course.code == "HSK2"]
    if hsk2_lessons:
        nodes.extend(
            _seed_stage(
                db,
                code="hsk2-stage-2",
                order_index=2,
                title="HSK 2 - Nâng cao",
                description="Các bài học HSK2 theo chủ đề và bài kiểm tra cuối chặng.",
                level="HSK2",
                stage_lessons=hsk2_lessons,
            )
        )
    return nodes


def _seed_learning_data(db: Session, user: User, lessons: list[Lesson], nodes: list[PathNode]) -> None:
    now = datetime.now(timezone.utc)
    today = date.today()

    initial_statuses = [("completed", 92.0, 3), ("in_progress", 65.0, 1)]
    for index, node in enumerate(nodes):
        status, score, stars = (
            initial_statuses[index] if index < len(initial_statuses) else ("locked", None, 0)
        )
        db.add(UserPathProgress(
            user_id=user.id, node_id=node.id, status=status, best_score=score, stars=stars,
            attempts_count=1 if score is not None else 0,
            unlocked_at=now - timedelta(days=6) if status != "locked" else None,
            completed_at=now - timedelta(days=3) if status == "completed" else None,
        ))

    # Bài 1: thẻ đã ôn vài lần, một nửa đến hạn hôm nay. Bài 2: thẻ mới đến hạn hôm nay.
    for i, word in enumerate(lessons[0].words):
        due = today if i % 2 == 0 else today + timedelta(days=i)
        db.add(SrsCard(user_id=user.id, word_id=word.id, ease_factor=2.5, interval_days=3,
                       repetitions=2, due_date=due, last_reviewed_at=now - timedelta(days=3)))
    for word in lessons[1].words[:5]:
        db.add(SrsCard(user_id=user.id, word_id=word.id, due_date=today))

    record_events(db, user, demo_events(user.id, lessons, days=30))


def demo_events(user_id, lessons: list[Lesson], days: int = 30) -> list[NewEvent]:
    """Sinh sự kiện học tập giả cho `days` ngày gần nhất (có vài ngày nghỉ).

    Id sinh cố định theo (user, ngày, thứ tự) nên chạy lại không bị nhân đôi.
    """
    tz = ZoneInfo("Asia/Ho_Chi_Minh")
    today = datetime.now(tz).date()
    rnd = random.Random(f"chailish-demo-{user_id}")
    words = [w for lesson in lessons for w in lesson.words]
    events: list[NewEvent] = []
    for back in range(days - 1, -1, -1):
        day = today - timedelta(days=back)
        # Nghỉ một số ngày cũ để heatmap có chỗ trống; 5 ngày gần nhất luôn học (streak).
        if back > 4 and rnd.random() < 0.25:
            continue
        clock = datetime.combine(day, datetime.min.time(), tz) + timedelta(hours=19, minutes=rnd.randint(0, 90))
        if back == 0:
            clock = min(clock, datetime.now(tz) - timedelta(minutes=30))
        seq = 0

        def add(type_: str, **kw) -> None:
            nonlocal clock, seq
            seq += 1
            events.append(NewEvent(
                id=uuid.uuid5(uuid.NAMESPACE_URL, f"chailish:demo:{user_id}:{day}:{seq}"),
                type=type_, occurred_at=clock, **kw,
            ))
            clock += timedelta(seconds=kw.get("duration_sec", 30))

        for _ in range(rnd.randint(4, 12)):
            w = rnd.choice(words)
            q = rnd.choice([3, 4, 4, 5, 5, 2])
            add(EventType.SRS_REVIEW, xp=1, duration_sec=12, ref_id=str(w.id), data={"quality": q})
        for _ in range(rnd.randint(1, 5)):
            w = rnd.choice(words)
            tones = {str(t): rnd.randint(55, 100) for t in (1, 2, 3, 4)}
            score = rnd.randint(60, 98)
            add(EventType.PRONUNCIATION_SCORED, xp=5 if score >= 90 else 2, duration_sec=40, score=score,
                ref_id=w.hanzi, data={"tones": tones})
        for _ in range(rnd.randint(0, 4)):
            ch = rnd.choice([c for w in words for c in w.hanzi])
            add(EventType.CHARACTER_WRITTEN, xp=2, duration_sec=60, score=rnd.randint(50, 100), ref_id=ch,
                data={"mode": rnd.choice(["trace", "free"]), "wrong_strokes": rnd.randint(0, 3)})
        if back in (20, 12, 3):
            lesson = lessons[min(len(lessons) - 1, {20: 0, 12: 0, 3: 1}[back])]
            add(EventType.LESSON_COMPLETED, xp=20, duration_sec=600, score=rnd.randint(75, 98), ref_id=lesson.code)
        if back % 6 == 1:
            add(EventType.AI_SESSION_FINISHED, xp=10, duration_sec=420, score=rnd.randint(60, 95),
                ref_id=f"demo-{day}", data={"lesson_id": lessons[0].id})
    return events


def _leaderboard_demo_events(user: User, lessons: list[Lesson], target_xp: int) -> list[NewEvent]:
    """Sinh các sự kiện học tập trong 7 ngày gần nhất để tổng XP tuần đạt `target_xp`."""
    tz = ZoneInfo("Asia/Ho_Chi_Minh")
    now = datetime.now(tz)
    today = now.date()
    lesson_ref = lessons[0].code if lessons else "hsk1-greetings-01"
    events: list[NewEvent] = []
    remaining = max(0, target_xp)
    day_offsets = [0, 1, 2, 3, 4]
    seq = 0
    while remaining > 0:
        back = day_offsets[seq % len(day_offsets)]
        day = today - timedelta(days=back)
        clock = datetime.combine(day, datetime.min.time(), tz) + timedelta(hours=18, minutes=(seq * 7) % 60)
        if back == 0:
            clock = min(clock, now - timedelta(minutes=15))
        chunk = min(remaining, 80 if seq % 2 == 0 else 45)
        remaining -= chunk
        seq += 1
        event_type = (
            EventType.PRONUNCIATION_SCORED
            if seq % 2 == 1
            else EventType.AI_SESSION_FINISHED
        )
        events.append(
            NewEvent(
                id=uuid.uuid5(uuid.NAMESPACE_URL, f"chailish:leaderboard:{user.email}:{seq}"),
                type=event_type,
                occurred_at=clock,
                xp=chunk,
                duration_sec=300,
                score=88.0,
                ref_id=f"lb-{user.email}-{seq}" if event_type == EventType.AI_SESSION_FINISHED else lesson_ref,
            )
        )
    return events


def seed_users(db: Session, lessons: list[Lesson], nodes: list[PathNode], reset: bool) -> list[str]:
    created: list[str] = []
    for spec in DEMO_USERS:
        user = db.scalar(select(User).where(User.email == spec["email"]))
        if user is not None and reset:
            db.execute(delete(User).where(User.id == user.id))
            db.flush()
            user = None
        if user is not None:
            continue  # giữ nguyên dữ liệu người dùng đã tạo từ lần chạy trước
        user = User(
            email=spec["email"], password_hash=hash_password(spec["password"]),
            full_name=spec["full_name"], display_name=spec["display_name"],
            avatar_url=spec.get("avatar_url"), level=spec["level"],
            xp_total=spec["xp_total"], placement_done=spec["with_progress"],
        )
        db.add(user)
        db.flush()
        if spec["with_progress"]:
            _seed_learning_data(db, user, lessons, nodes)
        elif spec.get("leaderboard_weekly_xp"):
            record_events(
                db,
                user,
                _leaderboard_demo_events(user, lessons, target_xp=spec["leaderboard_weekly_xp"]),
            )
        created.append(spec["email"])
    return created


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Nạp dữ liệu mẫu cho môi trường dev.")
    parser.add_argument("--reset", action="store_true", help="xóa và tạo lại các tài khoản demo")
    parser.add_argument(
        "--prune-lessons",
        action="store_true",
        help="Cho phép xóa bài cũ sau khi kiểm tra các dữ liệu phụ thuộc.",
    )
    args = parser.parse_args(argv)

    if settings.ENVIRONMENT == "production":
        print("Từ chối chạy: ENVIRONMENT=production. Script này chỉ dành cho dev.", file=sys.stderr)
        return 1

    if not any(DATA_DIR.glob("**/lesson-*.json")):
        print(
            f"Không tìm thấy bài học nào trong {DATA_DIR} "
            "(đặt LESSONS_DATA_DIR nếu để chỗ khác).",
            file=sys.stderr,
        )
        return 1

    try:
        with get_session_factory()() as db:
            if args.reset:
                reset_demo_state(db)
            lessons = seed_content(db, prune_lessons=args.prune_lessons)
            nodes = seed_path(db, lessons)
            created = seed_users(db, lessons, nodes, reset=False)
            db.commit()

            print("Đã nạp dữ liệu mẫu:")
            for lesson in lessons:
                print(f"  - Bài id={lesson.id} [{lesson.code}] {lesson.title}: {len(lesson.words)} từ")
            print(f"  - Lộ trình: {len(nodes)} mục trong các chặng HSK 1 & HSK 2")
            print("Tài khoản demo (mật khẩu chung: Demo12345):")
            for spec in DEMO_USERS:
                note = "mới tạo" if spec["email"] in created else "đã có, giữ nguyên (dùng --reset để tạo lại)"
                print(f"  - {spec['email']} ({note})")
    except ValueError as exc:
        print(f"Lỗi nạp dữ liệu mẫu: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
