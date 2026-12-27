import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/contracts/models/lesson.dart';
import '../../../../core/contracts/speech_services.dart';
import '../../../../core/widgets/glass.dart';
import '../lesson_providers.dart';

class WordDetailScreen extends ConsumerWidget {
  final int lessonId;
  final String wordCode;

  const WordDetailScreen({
    super.key,
    required this.lessonId,
    required this.wordCode,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lessonAsync = ref.watch(lessonDetailProvider(lessonId));
    return GlassScaffold(
      appBar: const GlassAppBar(title: Text('Từ Vựng')),
      body: lessonAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _WordDetailMessage(
          title: 'Không tải được từ vựng',
          message: '$error',
          action: GlassButton(
            label: 'Thử lại',
            icon: Icons.refresh_rounded,
            prominent: true,
            onPressed: () => ref.invalidate(lessonDetailProvider(lessonId)),
          ),
        ),
        data: (lesson) {
          if (lesson == null) {
            return const _WordDetailMessage(
              title: 'Không tìm thấy bài học',
              message: 'Không thể tải bài học chứa từ vựng này.',
            );
          }
          final matches = lesson.words.where((item) => item.code == wordCode);
          if (matches.isEmpty) {
            return const _WordDetailMessage(
              title: 'Không tìm thấy từ vựng',
              message: 'Từ này không có trong bài học.',
            );
          }
          return _WordContent(lessonId: lessonId, word: matches.first);
        },
      ),
    );
  }
}

class _WordContent extends ConsumerWidget {
  final int lessonId;
  final Word word;

  const _WordContent({required this.lessonId, required this.word});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final pad = MediaQuery.paddingOf(context);
    return ListView(
      padding: EdgeInsets.fromLTRB(20, pad.top + 16, 20, pad.bottom + 28),
      children: [
        GlassCard(
          thick: true,
          child: Column(
            children: [
              Text(
                word.hanzi,
                textAlign: TextAlign.center,
                style: theme.textTheme.displayMedium,
              ),
              const SizedBox(height: 8),
              Text(
                word.pinyin,
                style: theme.textTheme.titleLarge?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                word.meaningVi,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              if (word.hanViet != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Âm Hán Việt: ${word.hanViet}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              GlassIconButton(
                icon: Icons.volume_up_rounded,
                tooltip: 'Nghe phát âm mẫu',
                onPressed: () => _speak(context, ref, word.hanzi),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: GlassButton(
                label: 'Luyện phát âm',
                icon: Icons.mic_none_outlined,
                expand: true,
                onPressed: () => context.push(
                  Uri(
                    path: AppConstants.pronunciationRoute,
                    queryParameters: {
                      'lessonId': '$lessonId',
                      'word': word.hanzi,
                    },
                  ).toString(),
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
                  '${Uri.encodeQueryComponent(word.hanzi)}',
                ),
              ),
            ),
          ],
        ),
        if (word.example != null) ...[
          const SizedBox(height: 20),
          Text('Ví dụ', style: theme.textTheme.titleLarge),
          const SizedBox(height: 10),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        word.example!.hanzi,
                        style: theme.textTheme.headlineSmall,
                      ),
                    ),
                    GlassIconButton(
                      icon: Icons.volume_up_rounded,
                      tooltip: 'Nghe câu ví dụ',
                      size: 38,
                      onPressed: () =>
                          _speak(context, ref, word.example!.hanzi),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  word.example!.pinyin,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  word.example!.meaningVi,
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _speak(BuildContext context, WidgetRef ref, String text) async {
    try {
      await ref.read(ttsServiceProvider).speak(text);
    } catch (error, stackTrace) {
      debugPrint('Không phát được âm mẫu: $error\n$stackTrace');
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Không phát được âm mẫu: $error')),
        );
    }
  }
}

class _WordDetailMessage extends StatelessWidget {
  final String title;
  final String message;
  final Widget? action;

  const _WordDetailMessage({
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
