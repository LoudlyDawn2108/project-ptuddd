import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/contracts/models/lesson.dart';
import '../../../../core/contracts/models/path.dart';
import '../../../../core/contracts/progress_service.dart';
import '../../../../core/widgets/glass.dart';
import '../lesson_providers.dart';

class LessonDetailScreen extends ConsumerWidget {
  final int lessonId;

  const LessonDetailScreen({super.key, required this.lessonId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lessonAsync = ref.watch(lessonDetailProvider(lessonId));
    final progressAsync = ref.watch(lessonProgressProvider);
    return GlassScaffold(
      appBar: const GlassAppBar(title: Text('Chi Tiết Bài Học')),
      body: lessonAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _LessonDetailMessage(
          title: 'Không tải được bài học',
          message: '$error',
          action: GlassButton(
            label: 'Thử lại',
            icon: Icons.refresh_rounded,
            prominent: true,
            onPressed: () => ref.invalidate(lessonDetailProvider(lessonId)),
          ),
        ),
        data: (lesson) => lesson == null
            ? const _LessonDetailMessage(
                title: 'Không tìm thấy bài học',
                message: 'Bài học này không tồn tại hoặc đã bị gỡ.',
              )
            : progressAsync.when(
                loading: () => const Center(
                  child: CircularProgressIndicator(),
                ),
                error: (error, _) => _LessonDetailMessage(
                  title: 'Không tải được tiến độ bài học',
                  message: '$error',
                  action: GlassButton(
                    label: 'Thử lại',
                    icon: Icons.refresh_rounded,
                    prominent: true,
                    onPressed: () => ref.invalidate(learningEventsProvider),
                  ),
                ),
                data: (progress) =>
                    progress[lesson.code]?.unlocked == true
                    ? _LessonContent(lesson: lesson)
                    : _LessonDetailMessage(
                        title: 'Bài học đang bị khóa',
                        message:
                            'Hoàn thành bài học trước với ít nhất '
                            '${kPassScore.toInt()} điểm để mở khóa.',
                        action: GlassButton(
                          label: 'Quay lại danh sách bài học',
                          icon: Icons.arrow_back_rounded,
                          prominent: true,
                          onPressed: () => context.go(AppConstants.lessonsRoute),
                        ),
                      ),
              ),
      ),
    );
  }
}

class _LessonContent extends StatelessWidget {
  final Lesson lesson;

  const _LessonContent({required this.lesson});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pad = MediaQuery.paddingOf(context);
    return ListView(
      padding: EdgeInsets.fromLTRB(16, pad.top + 8, 16, pad.bottom + 28),
      children: [
        GlassCard(
          thick: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(lesson.title, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                '${lessonLevelLabel(lesson.level)}'
                '${lesson.topic == null ? '' : ' · ${_capitalize(lesson.topic!)}'}'
                ' · ${lesson.words.length} từ mới',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (lesson.description?.isNotEmpty == true) ...[
                const SizedBox(height: 10),
                Text(lesson.description!, style: theme.textTheme.bodyMedium),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text('Từ vựng mới', style: theme.textTheme.titleLarge),
        const SizedBox(height: 10),
        if (lesson.words.isNotEmpty) ...[
          Row(
            children: [
              Expanded(
                child: GlassButton(
                  label: 'Luyện phát âm',
                  icon: Icons.mic_none_outlined,
                  expand: true,
                  onPressed: () => context.push(
                    '${AppConstants.pronunciationRoute}?lessonId=${lesson.id}',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GlassButton(
                  label: 'Luyện viết',
                  icon: Icons.brush_outlined,
                  expand: true,
                  onPressed: () => context.push(
                    '${AppConstants.writingRoute}?hanzi='
                    '${Uri.encodeQueryComponent(lesson.words.map((w) => w.hanzi).join())}',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        GlassCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var index = 0; index < lesson.words.length; index++) ...[
                _WordRow(
                  word: lesson.words[index],
                  onTap: () => context.push(
                    '${AppConstants.lessonsRoute}/${lesson.id}/words/'
                    '${Uri.encodeComponent(lesson.words[index].code)}',
                  ),
                ),
                if (index < lesson.words.length - 1)
                  Divider(
                    height: 1,
                    indent: 16,
                    endIndent: 16,
                    color: theme.colorScheme.outlineVariant,
                  ),
              ],
            ],
          ),
        ),
        if (lesson.grammarPoints.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('Ngữ pháp chính', style: theme.textTheme.titleLarge),
          const SizedBox(height: 10),
          for (final point in lesson.grammarPoints) ...[
            GlassCard(
              thick: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(point.pattern, style: theme.textTheme.titleMedium),
                  if (point.explanationVi.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      point.explanationVi,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  for (final example in point.examples) ...[
                    const SizedBox(height: 8),
                    Text(example, style: theme.textTheme.bodyMedium),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
        const SizedBox(height: 12),
        GlassButton(
          label: 'Bắt đầu luyện tập',
          icon: Icons.play_arrow_rounded,
          prominent: true,
          expand: true,
          onPressed: lesson.words.isEmpty
              ? null
              : () => context.push(
                  '${AppConstants.lessonsRoute}/${lesson.id}/practice',
                ),
        ),
        const SizedBox(height: 10),
        GlassButton(
          label: 'Trò chuyện cùng AI',
          icon: Icons.smart_toy_outlined,
          expand: true,
          onPressed: () => context.push(
            Uri(
              path: AppConstants.aiChatRoute,
              queryParameters: {
                'lessonId': '${lesson.id}',
                'title': lesson.title,
              },
            ).toString(),
          ),
        ),
      ],
    );
  }
}

class _WordRow extends StatelessWidget {
  final Word word;
  final VoidCallback onTap;

  const _WordRow({required this.word, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      onTap: onTap,
      minVerticalPadding: 12,
      title: Text(word.hanzi, style: theme.textTheme.titleLarge),
      subtitle: Text(
        '${word.pinyin} · ${word.meaningVi}',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _LessonDetailMessage extends StatelessWidget {
  final String title;
  final String message;
  final Widget? action;

  const _LessonDetailMessage({
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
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
      ),
    );
  }
}

String _capitalize(String value) =>
    value.isEmpty ? value : '${value[0].toUpperCase()}${value.substring(1)}';
