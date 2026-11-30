import 'package:flutter/material.dart';

import '../../../core/contracts/models/learning_event.dart';
import '../../../core/contracts/models/lesson.dart';
import '../../../core/contracts/models/path.dart';
import '../../../core/contracts/progress_service.dart';
import '../../../core/theme/app_colors.dart';

/// Nhóm huy hiệu để lọc và trình bày trong bộ sưu tập.
enum BadgeCategory {
  streak('Chuỗi ngày'),
  writing('Viết Hán tự'),
  vocabulary('Từ vựng'),
  pronunciation('Phát âm'),
  milestone('Cột mốc');

  final String label;
  const BadgeCategory(this.label);
}

typedef BadgeProgressCalculator =
    double Function(List<LearningEvent> events, List<Lesson> lessons);

/// Định nghĩa một huy hiệu trong danh mục thành tích ChaiLish.
class BadgeDefinition {
  final String id;
  final String title;
  final String description;
  final BadgeCategory category;
  final IconData icon;
  final Color color;
  final BadgeProgressCalculator progressCalculator;

  const BadgeDefinition({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.icon,
    required this.color,
    required this.progressCalculator,
  });

  /// Tiến độ hoàn thành trong khoảng 0.0..1.0.
  double progress(List<LearningEvent> events, List<Lesson> lessons) =>
      progressCalculator(events, lessons).clamp(0.0, 1.0).toDouble();
}

/// Trạng thái tính toán của một huy hiệu cho người dùng hiện tại.
class BadgeStatus {
  final BadgeDefinition badge;
  final double progress;

  const BadgeStatus({required this.badge, required this.progress});

  bool get isUnlocked => progress >= 1.0;

  int get progressPercent => (progress * 100).round().clamp(0, 100);
}

double _streakProgress(List<LearningEvent> events, int targetDays) {
  if (targetDays <= 0) return 1.0;
  final longest = ProgressSummary.from(events).longestStreak;
  return (longest / targetDays).clamp(0.0, 1.0);
}

double _writingProgress(List<LearningEvent> events, int targetHanzi) {
  if (targetHanzi <= 0) return 1.0;
  final uniqueHanzi = <String>{};
  for (final e in events) {
    if (e.type != LearningEventType.characterWritten) continue;
    if ((e.score ?? 0) < 80) continue;
    final ref = e.refId?.trim();
    if (ref != null && ref.isNotEmpty) {
      uniqueHanzi.add(ref);
    }
  }
  return (uniqueHanzi.length / targetHanzi).clamp(0.0, 1.0);
}

double _vocabProgress(List<LearningEvent> events, int targetWords) {
  if (targetWords <= 0) return 1.0;
  final masteredWords = <String>{};
  for (final e in events) {
    if (e.type != LearningEventType.srsReview) continue;
    final quality = (e.data?['quality'] as num?)?.toInt();
    if (quality == null || quality < 4) continue;
    final ref = e.refId?.trim();
    if (ref != null && ref.isNotEmpty) {
      masteredWords.add(ref);
    }
  }
  return (masteredWords.length / targetWords).clamp(0.0, 1.0);
}

double _completeHsk1Progress(List<LearningEvent> events, List<Lesson> lessons) {
  final hsk1Lessons = lessons.where((l) => l.level == 'HSK1').toList();
  if (hsk1Lessons.isEmpty) return 0.0;
  final passedCodes = <String>{};
  for (final e in events) {
    if (e.type != LearningEventType.lessonCompleted) continue;
    if ((e.score ?? 0) < kPassScore) continue;
    final ref = e.refId?.trim();
    if (ref != null && ref.isNotEmpty) {
      passedCodes.add(ref);
    }
  }
  var completed = 0;
  for (final lesson in hsk1Lessons) {
    if (passedCodes.contains(lesson.code)) {
      completed++;
    }
  }
  return (completed / hsk1Lessons.length).clamp(0.0, 1.0);
}

double _pronunciationProgress(List<LearningEvent> events, int targetCount) {
  if (targetCount <= 0) return 1.0;
  var count = 0;
  for (final e in events) {
    if (e.type == LearningEventType.pronunciationScored &&
        (e.score ?? 0) >= 90) {
      count++;
    }
  }
  return (count / targetCount).clamp(0.0, 1.0);
}

double _firstLessonProgress(List<LearningEvent> events, List<Lesson> _) {
  final completed = events.any(
    (e) =>
        e.type == LearningEventType.lessonCompleted &&
        (e.score == null || e.score! >= kPassScore),
  );
  return completed ? 1.0 : 0.0;
}

double _aiSessionsProgress(List<LearningEvent> events, int targetSessions) {
  if (targetSessions <= 0) return 1.0;
  var count = 0;
  for (final e in events) {
    if (e.type == LearningEventType.aiSessionFinished) {
      count++;
    }
  }
  return (count / targetSessions).clamp(0.0, 1.0);
}

/// Danh mục 16 huy hiệu thành tích học tập của ChaiLish.
final List<BadgeDefinition> badgeCatalog = List.unmodifiable([
  // ── Chuỗi ngày (Streak) ───────────────────────────────────────────
  BadgeDefinition(
    id: 'streak_3',
    title: 'Khởi Đầu Bền Bỉ',
    description: 'Duy trì chuỗi học 3 ngày liên tiếp',
    category: BadgeCategory.streak,
    icon: Icons.local_fire_department_outlined,
    color: AppColors.clay,
    progressCalculator: (events, _) => _streakProgress(events, 3),
  ),
  BadgeDefinition(
    id: 'streak_7',
    title: 'Một Tuần Kiên Trì',
    description: 'Duy trì chuỗi học 7 ngày liên tiếp',
    category: BadgeCategory.streak,
    icon: Icons.whatshot_outlined,
    color: AppColors.clayDeep,
    progressCalculator: (events, _) => _streakProgress(events, 7),
  ),
  BadgeDefinition(
    id: 'streak_30',
    title: 'Thói Quen Vàng',
    description: 'Duy trì chuỗi học 30 ngày liên tiếp',
    category: BadgeCategory.streak,
    icon: Icons.workspace_premium_outlined,
    color: AppColors.warningOrange,
    progressCalculator: (events, _) => _streakProgress(events, 30),
  ),

  // ── Viết Hán tự (Writing) ─────────────────────────────────────────
  BadgeDefinition(
    id: 'writing_1',
    title: 'Nét Bút Đầu Tiên',
    description: 'Viết đúng 1 chữ Hán đạt từ 80 điểm',
    category: BadgeCategory.writing,
    icon: Icons.brush_outlined,
    color: AppColors.heather,
    progressCalculator: (events, _) => _writingProgress(events, 1),
  ),
  BadgeDefinition(
    id: 'writing_10',
    title: 'Tập Viết Thành Thạo',
    description: 'Viết đúng 10 chữ Hán khác nhau (≥ 80 điểm)',
    category: BadgeCategory.writing,
    icon: Icons.edit_outlined,
    color: AppColors.heather,
    progressCalculator: (events, _) => _writingProgress(events, 10),
  ),
  BadgeDefinition(
    id: 'writing_50',
    title: 'Bút Lực Vững Vàng',
    description: 'Viết đúng 50 chữ Hán khác nhau (≥ 80 điểm)',
    category: BadgeCategory.writing,
    icon: Icons.draw_outlined,
    color: AppColors.heather,
    progressCalculator: (events, _) => _writingProgress(events, 50),
  ),
  BadgeDefinition(
    id: 'writing_100',
    title: 'Bậc Thầy Hán Tự',
    description: 'Viết đúng 100 chữ Hán khác nhau (≥ 80 điểm)',
    category: BadgeCategory.writing,
    icon: Icons.auto_awesome_outlined,
    color: AppColors.heather,
    progressCalculator: (events, _) => _writingProgress(events, 100),
  ),

  // ── Từ vựng (Vocabulary) ──────────────────────────────────────────
  BadgeDefinition(
    id: 'vocab_10',
    title: 'Mười Từ Đầu Tiên',
    description: 'Ôn thuộc 10 từ vựng (đánh giá ≥ 4)',
    category: BadgeCategory.vocabulary,
    icon: Icons.style_outlined,
    color: AppColors.secondaryDark,
    progressCalculator: (events, _) => _vocabProgress(events, 10),
  ),
  BadgeDefinition(
    id: 'vocab_50',
    title: 'Kho Từ Sơ Cấp',
    description: 'Ôn thuộc 50 từ vựng (đánh giá ≥ 4)',
    category: BadgeCategory.vocabulary,
    icon: Icons.menu_book_outlined,
    color: AppColors.secondaryDark,
    progressCalculator: (events, _) => _vocabProgress(events, 50),
  ),
  BadgeDefinition(
    id: 'vocab_100',
    title: 'Nhà Sưu Tập Từ Vựng',
    description: 'Ôn thuộc 100 từ vựng (đánh giá ≥ 4)',
    category: BadgeCategory.vocabulary,
    icon: Icons.library_books_outlined,
    color: AppColors.secondaryDark,
    progressCalculator: (events, _) => _vocabProgress(events, 100),
  ),
  BadgeDefinition(
    id: 'hsk1_complete',
    title: 'Chinh Phục HSK 1',
    description: 'Hoàn thành tất cả bài học HSK 1 (≥ 70 điểm)',
    category: BadgeCategory.vocabulary,
    icon: Icons.school_outlined,
    color: AppColors.sky,
    progressCalculator: _completeHsk1Progress,
  ),

  // ── Phát âm (Pronunciation) ───────────────────────────────────────
  BadgeDefinition(
    id: 'pronunciation_1',
    title: 'Âm Chuẩn Đầu Tiên',
    description: 'Đạt từ 90 điểm chấm phát âm 1 lần',
    category: BadgeCategory.pronunciation,
    icon: Icons.mic_none_outlined,
    color: AppColors.fig,
    progressCalculator: (events, _) => _pronunciationProgress(events, 1),
  ),
  BadgeDefinition(
    id: 'pronunciation_10',
    title: 'Giọng Đọc Tự Tin',
    description: 'Đạt từ 90 điểm chấm phát âm 10 lần',
    category: BadgeCategory.pronunciation,
    icon: Icons.record_voice_over_outlined,
    color: AppColors.fig,
    progressCalculator: (events, _) => _pronunciationProgress(events, 10),
  ),
  BadgeDefinition(
    id: 'pronunciation_30',
    title: 'Phát Âm Chuẩn Xác',
    description: 'Đạt từ 90 điểm chấm phát âm 30 lần',
    category: BadgeCategory.pronunciation,
    icon: Icons.graphic_eq_outlined,
    color: AppColors.fig,
    progressCalculator: (events, _) => _pronunciationProgress(events, 30),
  ),

  // ── Cột mốc (Milestones) ──────────────────────────────────────────
  BadgeDefinition(
    id: 'first_lesson',
    title: 'Bước Chân Đầu Tiên',
    description: 'Hoàn thành bài học đầu tiên',
    category: BadgeCategory.milestone,
    icon: Icons.flag_outlined,
    color: AppColors.olive,
    progressCalculator: _firstLessonProgress,
  ),
  BadgeDefinition(
    id: 'ai_chat_5',
    title: 'Bạn Đồng Hành AI',
    description: 'Hoàn thành 5 phiên luyện hội thoại với AI',
    category: BadgeCategory.milestone,
    icon: Icons.smart_toy_outlined,
    color: AppColors.cactus,
    progressCalculator: (events, _) => _aiSessionsProgress(events, 5),
  ),
]);

/// Tính danh sách [BadgeStatus] từ sự kiện học tập và danh mục bài học.
List<BadgeStatus> evaluateBadges({
  required List<BadgeDefinition> catalog,
  required List<LearningEvent> events,
  required List<Lesson> lessons,
}) {
  return [
    for (final badge in catalog)
      BadgeStatus(badge: badge, progress: badge.progress(events, lessons)),
  ];
}
