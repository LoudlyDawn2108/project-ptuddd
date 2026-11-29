import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/contracts/models/lesson.dart';
import '../../../../core/contracts/progress_service.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass.dart';
import '../lesson_providers.dart';

class LessonListScreen extends ConsumerWidget {
  const LessonListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lessonsAsync = ref.watch(filteredLessonsProvider);
    final allLessons = ref.watch(lessonsProvider).value ?? const <Lesson>[];
    final progressAsync = ref.watch(lessonProgressProvider);
    final filter = ref.watch(lessonFilterProvider);
    final topics =
        allLessons
            .where(
              (lesson) =>
                  (lesson.level == 'HSK1' || lesson.level == 'HSK2') &&
                  (filter.level == null || lesson.level == filter.level),
            )
            .map((lesson) => lesson.topic)
            .whereType<String>()
            .toSet()
            .toList()
          ..sort();

    return GlassScaffold(
      appBar: const GlassAppBar(title: Text('Danh Sách Bài Học')),
      body: Builder(
        builder: (context) {
          final pad = MediaQuery.paddingOf(context);
          return lessonsAsync.when(
            skipLoadingOnReload: true,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => _LessonMessage(
              icon: CupertinoIcons.wifi_slash,
              title: 'Không tải được bài học',
              message: '$error',
              action: GlassButton(
                label: 'Thử lại',
                icon: Icons.refresh_rounded,
                prominent: true,
                onPressed: () => ref.invalidate(lessonsProvider),
              ),
            ),
            data: (lessons) {
              if (progressAsync.hasError) {
                return _LessonMessage(
                  icon: Icons.error_outline_rounded,
                  title: 'Không tải được tiến độ bài học',
                  message: '${progressAsync.error}',
                  action: GlassButton(
                    label: 'Thử lại',
                    icon: Icons.refresh_rounded,
                    prominent: true,
                    onPressed: () => ref.invalidate(learningEventsProvider),
                  ),
                );
              }
              final progress =
                  progressAsync.asData?.value ??
                  const <String, LessonProgress>{};
              return ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  pad.top + 8,
                  16,
                  pad.bottom + 28,
                ),
                children: [
                  _LevelFilters(
                    selected: filter.level,
                    onSelected: (level) => ref
                        .read(lessonFilterProvider.notifier)
                        .selectLevel(level),
                  ),
                  if (topics.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Chủ đề',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        ChoiceChip(
                          key: const Key('lesson-topic-all'),
                          label: const Text('Tất cả'),
                          selected: filter.topic == null,
                          onSelected: (_) => ref
                              .read(lessonFilterProvider.notifier)
                              .selectTopic(null),
                        ),
                        for (final topic in topics)
                          ChoiceChip(
                            label: Text(_capitalize(topic)),
                            selected: filter.topic == topic,
                            onSelected: (_) => ref
                                .read(lessonFilterProvider.notifier)
                                .selectTopic(topic),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 20),
                  if (lessons.isEmpty)
                    const _LessonMessage(
                      icon: Icons.search_off_rounded,
                      title: 'Chưa có bài học phù hợp',
                      message: 'Thử chọn cấp độ hoặc chủ đề khác.',
                    )
                  else
                    for (var index = 0; index < lessons.length; index++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _LessonTile(
                          lesson: lessons[index],
                          progress:
                              progress[lessons[index].code] ??
                              const LessonProgress(
                                bestScore: null,
                                stars: 0,
                                unlocked: false,
                              ),
                          onTap: () => context.push(
                            '${AppConstants.lessonsRoute}/${lessons[index].id}',
                          ),
                        ),
                      ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _LevelFilters extends StatelessWidget {
  final String? selected;
  final ValueChanged<String?> onSelected;

  const _LevelFilters({required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      ChoiceChip(
        key: const Key('lesson-level-all'),
        label: const Text('Tất cả'),
        selected: selected == null,
        onSelected: (_) => onSelected(null),
      ),
      for (final level in const ['HSK1', 'HSK2'])
        ChoiceChip(
          key: ValueKey('lesson-level-$level'),
          label: Text(level == 'HSK1' ? 'HSK 1' : 'HSK 2'),
          selected: selected == level,
          onSelected: (_) => onSelected(level),
        ),
    ],
  );
}

class _LessonTile extends StatelessWidget {
  final Lesson lesson;
  final LessonProgress progress;
  final VoidCallback onTap;

  const _LessonTile({
    required this.lesson,
    required this.progress,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locked = !progress.unlocked;
    return GlassCard(
      key: ValueKey('lesson-${lesson.code}'),
      onTap: locked ? null : onTap,
      child: Row(
        children: [
          Icon(
            locked
                ? Icons.lock_outline_rounded
                : (progress.completed
                      ? Icons.check_circle_outline
                      : Icons.play_circle_outline),
            color: locked ? theme.colorScheme.onSurfaceVariant : AppColors.sky,
            size: 36,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(lesson.title, style: theme.textTheme.titleMedium),
                const SizedBox(height: 3),
                Text(
                  '${lessonLevelLabel(lesson.level)}'
                  '${lesson.topic == null ? '' : ' · ${_capitalize(lesson.topic!)}'}'
                  ' · ${lesson.words.length} từ',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (var star = 1; star <= 3; star++)
                      Icon(
                        Icons.star_rounded,
                        size: 18,
                        color: star <= progress.stars
                            ? AppColors.warningOrange
                            : theme.colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.35,
                              ),
                      ),
                    const SizedBox(width: 6),
                    Text(
                      progress.bestScore == null
                          ? (locked
                                ? 'Hoàn thành bài trước để mở khóa'
                                : 'Chưa hoàn thành')
                          : '${progress.bestScore!.toStringAsFixed(0)} điểm',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (!locked)
            Icon(
              Icons.chevron_right_rounded,
              color: theme.colorScheme.onSurfaceVariant,
            ),
        ],
      ),
    );
  }
}

class _LessonMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const _LessonMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 52, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (action != null) ...[const SizedBox(height: 20), action!],
        ],
      ),
    );
  }
}

String _capitalize(String value) =>
    value.isEmpty ? value : '${value[0].toUpperCase()}${value.substring(1)}';
