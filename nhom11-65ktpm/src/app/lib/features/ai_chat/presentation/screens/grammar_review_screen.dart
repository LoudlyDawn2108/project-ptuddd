import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass.dart';
import '../../application/grammar_review_provider.dart';
import '../../data/models/ai_chat_models.dart';
import '../widgets/centered_message.dart';
import '../widgets/chat_bubbles.dart' show hanziFontFallback;

/// Các điểm ngữ pháp hay sai: nhắc lại cách dùng, câu đã sai, và mở phiên AI ôn riêng điểm đó.
class GrammarReviewScreen extends ConsumerWidget {
  const GrammarReviewScreen({super.key});

  Future<void> _practice(BuildContext context, WidgetRef ref, GrammarReviewItem item) async {
    await context.push(
      Uri(
        path: AppConstants.aiChatRoute,
        queryParameters: {
          'lessonId': '${item.lessonId}',
          if (item.lessonTitle != null) 'title': item.lessonTitle!,
          if (item.isGrammarPoint) 'focus': item.key,
        },
      ).toString(),
    );
    // Vừa luyện xong: điểm đã dùng đúng lại sẽ rời danh sách.
    if (context.mounted) ref.invalidate(grammarReviewProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final review = ref.watch(grammarReviewProvider);
    return GlassScaffold(
      appBar: const GlassAppBar(title: Text('Ngữ Pháp Hay Sai')),
      body: review.when(
        skipLoadingOnReload: true,
        skipLoadingOnRefresh: true,
        loading: () => const Center(child: CupertinoActivityIndicator(radius: 14)),
        error: (error, _) => CenteredMessage(
          icon: Icons.cloud_off_outlined,
          text: error is ApiException
              ? error.message
              : 'Không tải được danh sách ôn tập. Vui lòng thử lại.',
          actionLabel: 'Thử lại',
          onAction: () => ref.invalidate(grammarReviewProvider),
        ),
        data: (items) => items.isEmpty
            ? const CenteredMessage(
                icon: Icons.verified_outlined,
                text: 'Chưa có điểm ngữ pháp nào cần ôn. Trò chuyện với trợ lý AI sau mỗi bài, '
                    'những điểm bạn hay sai sẽ hiện ở đây.',
              )
            : Builder(
                builder: (context) {
                  final pad = MediaQuery.paddingOf(context);
                  final muted = Theme.of(context).colorScheme.onSurfaceVariant;
                  return ListView(
                    padding: EdgeInsets.fromLTRB(16, pad.top + 12, 16, pad.bottom + 24),
                    children: [
                      Text(
                        'Lấy từ các câu bạn trả lời AI gần đây. Dùng đúng lại vài lần thì điểm đó tự rời danh sách.',
                        style: TextStyle(color: muted),
                      ),
                      const SizedBox(height: 12),
                      for (final (i, item) in items.indexed)
                        EntranceAnimation(
                          index: i,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _ReviewCard(
                              item: item,
                              onPractice: item.lessonId == null ? null : () => _practice(context, ref, item),
                              onOpenLesson: item.lessonId == null
                                  ? null
                                  : () => context.push('${AppConstants.lessonsRoute}/${item.lessonId}'),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  final GrammarReviewItem item;
  final VoidCallback? onPractice;
  final VoidCallback? onOpenLesson;

  const _ReviewCard({required this.item, required this.onPractice, required this.onOpenLesson});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    const hanzi = TextStyle(fontSize: 17, fontFamilyFallback: hanziFontFallback);
    return GlassCard(
      key: Key('review-${item.key}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  item.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontFamilyFallback: hanziFontFallback,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Sai ${item.errorCount} lần',
                style: const TextStyle(color: AppColors.errorRed, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          if (item.lessonTitle != null)
            Text('Bài: ${item.lessonTitle}', style: theme.textTheme.bodySmall?.copyWith(color: muted)),
          if ((item.explanationVi ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(item.explanationVi!),
          ],
          for (final example in item.examples.take(2))
            Padding(padding: const EdgeInsets.only(top: 4), child: Text('Ví dụ: $example', style: hanzi)),
          if (item.mistakes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Câu bạn đã sai', style: theme.textTheme.labelLarge),
            for (final m in item.mistakes) _MistakeRow(mistake: m),
          ],
          const SizedBox(height: 14),
          if (onPractice != null)
            GlassButton(
              key: Key('practice-${item.key}'),
              label: item.isGrammarPoint ? 'Ôn điểm này cùng AI' : 'Ôn bài này cùng AI',
              icon: Icons.smart_toy_outlined,
              prominent: true,
              expand: true,
              onPressed: onPractice,
            ),
          if (onOpenLesson != null) ...[
            const SizedBox(height: 8),
            GlassButton(label: 'Xem lại bài học', icon: Icons.menu_book_outlined, expand: true, onPressed: onOpenLesson),
          ],
        ],
      ),
    );
  }
}

class _MistakeRow extends StatelessWidget {
  final GrammarMistake mistake;

  const _MistakeRow({required this.mistake});

  @override
  Widget build(BuildContext context) {
    const hanzi = TextStyle(fontSize: 17, fontFamilyFallback: hanziFontFallback);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    Widget line(IconData icon, Color color, String text) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.only(top: 4), child: Icon(icon, size: 16, color: color)),
            const SizedBox(width: 6),
            Expanded(child: Text(text, style: hanzi)),
          ],
        );
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line(Icons.close, AppColors.errorRed, mistake.sentence),
          if ((mistake.correctedSentence ?? '').isNotEmpty)
            line(Icons.check, AppColors.jadeGreen, mistake.correctedSentence!),
          if (mistake.explanationVi.isNotEmpty)
            Text(mistake.explanationVi, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: muted)),
        ],
      ),
    );
  }
}
