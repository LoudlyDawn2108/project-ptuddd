import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/lesson_repository.dart';
import '../../../core/contracts/models/learning_event.dart';
import '../../../core/contracts/models/lesson.dart';
import '../../../core/contracts/models/path.dart';
import '../../../core/contracts/placement_unlock.dart';
import '../../../core/contracts/progress_service.dart';

final lessonsProvider = FutureProvider<List<Lesson>>(
  (ref) => ref.watch(lessonRepositoryProvider).lessons(),
);

final lessonDetailProvider = FutureProvider.family<Lesson?, int>(
  (ref, id) => ref.watch(lessonRepositoryProvider).lessonById(id),
);

class LessonFilter {
  final String? level;
  final String? topic;

  const LessonFilter({this.level = 'HSK1', this.topic});
}

class LessonFilterController extends Notifier<LessonFilter> {
  @override
  LessonFilter build() => const LessonFilter();

  void selectLevel(String? level) => state = LessonFilter(level: level);

  void selectTopic(String? topic) =>
      state = LessonFilter(level: state.level, topic: topic);
}

final lessonFilterProvider =
    NotifierProvider<LessonFilterController, LessonFilter>(
      LessonFilterController.new,
    );

final filteredLessonsProvider = FutureProvider<List<Lesson>>((ref) async {
  final lessons = await ref.watch(lessonsProvider.future);
  final filter = ref.watch(lessonFilterProvider);
  return lessons.where((lesson) {
    if (lesson.level != 'HSK1' && lesson.level != 'HSK2') return false;
    final matchesLevel = filter.level == null || lesson.level == filter.level;
    final matchesTopic = filter.topic == null || lesson.topic == filter.topic;
    return matchesLevel && matchesTopic;
  }).toList();
});

String lessonLevelLabel(String level) {
  final hskNumber = RegExp(r'^HSK(\d+)$').firstMatch(level);
  return hskNumber == null ? level : 'HSK ${hskNumber.group(1)}';
}

class LessonProgress {
  final double? bestScore;
  final int stars;
  final bool unlocked;

  /// Được bỏ qua nhờ kiểm tra đầu vào: chưa học nhưng không chặn bài sau.
  final bool skippedByPlacement;

  const LessonProgress({
    required this.bestScore,
    required this.stars,
    required this.unlocked,
    this.skippedByPlacement = false,
  });

  bool get completed => (bestScore ?? 0) >= kPassScore;
}

List<Lesson> _orderedHskLessons(List<Lesson> lessons) =>
    lessons
        .where((lesson) => lesson.level == 'HSK1' || lesson.level == 'HSK2')
        .toList()
      ..sort((a, b) {
        final levelOrder = _levelOrder(a.level).compareTo(_levelOrder(b.level));
        return levelOrder != 0 ? levelOrder : a.order.compareTo(b.order);
      });

Map<String, LessonProgress> buildLessonProgress(
  List<Lesson> lessons,
  Iterable<LearningEvent> events,
) {
  final skipped = lessonsPassedByPlacement(lessons, events);
  final bestScores = <String, double>{};
  for (final event in events) {
    if (event.type != LearningEventType.lessonCompleted ||
        event.refId == null ||
        event.score == null) {
      continue;
    }
    final previous = bestScores[event.refId!];
    if (previous == null || event.score! > previous) {
      bestScores[event.refId!] = event.score!;
    }
  }

  final ordered = _orderedHskLessons(lessons);

  var previousPassed = true;
  final progress = <String, LessonProgress>{
    for (final lesson in lessons.where(
      (lesson) => lesson.level != 'HSK1' && lesson.level != 'HSK2',
    ))
      lesson.code: LessonProgress(
        bestScore: bestScores[lesson.code],
        stars: starsForScore(bestScores[lesson.code]),
        unlocked: true,
      ),
  };
  for (final lesson in ordered) {
    final score = bestScores[lesson.code];
    progress[lesson.code] = LessonProgress(
      bestScore: score,
      stars: starsForScore(score),
      // Bài đã đạt hoặc được bỏ qua thì luôn vào lại được, kể cả khi bài trước chưa đạt.
      unlocked:
          previousPassed ||
          (score ?? 0) >= kPassScore ||
          skipped.contains(lesson.code),
      skippedByPlacement: skipped.contains(lesson.code),
    );
    if (lesson.words.isNotEmpty) {
      previousPassed =
          (score ?? 0) >= kPassScore || skipped.contains(lesson.code);
    }
  }
  return progress;
}

final lessonProgressProvider =
    Provider<AsyncValue<Map<String, LessonProgress>>>((ref) {
      final lessons = ref.watch(lessonsProvider);
      final events = ref.watch(learningEventsProvider);
      return lessons.when(
        data: (lessonList) => events.when(
          data: (eventList) =>
              AsyncData(buildLessonProgress(lessonList, eventList)),
          error: (error, stackTrace) => AsyncError(error, stackTrace),
          loading: () => const AsyncLoading(),
        ),
        error: (error, stackTrace) => AsyncError(error, stackTrace),
        loading: () => const AsyncLoading(),
      );
    });

/// Bài người học đang học tới: bài đầu tiên đã mở mà chưa đạt.
/// Học hết rồi thì trả về bài cuối để vẫn ôn được.
Lesson? currentLesson(List<Lesson> lessons, Iterable<LearningEvent> events) {
  final progress = buildLessonProgress(lessons, events);
  final ordered = _orderedHskLessons(lessons).where((l) => l.words.isNotEmpty);
  for (final lesson in ordered) {
    final p = progress[lesson.code]!;
    if (p.unlocked && !p.completed && !p.skippedByPlacement) return lesson;
  }
  return ordered.lastOrNull;
}

final currentLessonProvider = FutureProvider<Lesson?>((ref) async {
  final lessons = await ref.watch(lessonsProvider.future);
  final events = await ref.watch(learningEventsProvider.future);
  return currentLesson(lessons, events);
});

/// Bài kế tiếp trong lộ trình HSK1 → HSK2, bỏ qua bài chưa có từ vựng.
Lesson? lessonAfter(List<Lesson> lessons, Lesson lesson) {
  final ordered = _orderedHskLessons(lessons);
  final index = ordered.indexWhere((l) => l.code == lesson.code);
  if (index < 0) return null;
  return ordered.skip(index + 1).where((l) => l.words.isNotEmpty).firstOrNull;
}

int _levelOrder(String level) => switch (level) {
  'HSK1' => 1,
  'HSK2' => 2,
  _ => 99,
};
