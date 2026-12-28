import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/widgets/glass.dart';
import '../../../lessons/presentation/lesson_providers.dart';
import '../../data/ai_chat_repository.dart';
import '../../data/models/ai_chat_models.dart';
import '../widgets/centered_message.dart';
import '../widgets/chat_bubbles.dart' show scoreColor;
import '../widgets/grammar_review_card.dart';

final aiConversationsProvider = FutureProvider.autoDispose<List<AiConversation>>(
  (ref) async {
  // Phiên mở ra rồi thoát, chưa trả lời câu nào thì không có gì để xem lại.
  final all = await ref.watch(aiChatRepositoryProvider).listConversations();
  return [for (final c in all) if (c.turnCount > 0) c];
},
  // Lỗi (chưa đăng nhập, mất mạng) hiện ngay kèm nút thử lại, không tự gọi lại ngầm.
  retry: (_, _) => null,
);

/// Lịch sử trò chuyện với trợ lý AI: xem lại phiên đã xong, học tiếp phiên đang dở.
class AiChatHistoryScreen extends ConsumerWidget {
  const AiChatHistoryScreen({super.key});

  Future<void> _open(BuildContext context, WidgetRef ref, AiConversation conv, String title) async {
    await context.push(
      conv.isCompleted
          ? '${AppConstants.aiChatRoute}/summary/${conv.id}'
          : Uri(
              path: AppConstants.aiChatRoute,
              queryParameters: {
                'lessonId': '${conv.lessonId ?? 1}',
                'title': title,
                'conversationId': conv.id,
              },
            ).toString(),
    );
    // Phiên dở có thể vừa được học tiếp hoặc kết thúc.
    if (context.mounted) ref.invalidate(aiConversationsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conversations = ref.watch(aiConversationsProvider);
    final titles = {
      for (final lesson in ref.watch(lessonsProvider).value ?? const []) lesson.id: lesson.title,
    };
    return GlassScaffold(
      appBar: const GlassAppBar(title: Text('Lịch Sử Trò Chuyện AI')),
      body: conversations.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CupertinoActivityIndicator(radius: 14)),
        error: (error, _) {
          final needsLogin = error is ApiException && error.statusCode == 401;
          return CenteredMessage(
            icon: needsLogin ? Icons.lock_outline_rounded : Icons.cloud_off_outlined,
            text: needsLogin
                ? 'Đăng nhập để xem lịch sử trò chuyện.'
                : (error is ApiException ? error.message : 'Không tải được lịch sử. Vui lòng thử lại.'),
            actionLabel: needsLogin ? 'Đăng nhập' : 'Thử lại',
            onAction: () async {
              if (needsLogin) await context.push(AppConstants.loginRoute);
              if (context.mounted) ref.invalidate(aiConversationsProvider);
            },
          );
        },
        data: (items) => items.isEmpty
            ? const CenteredMessage(
                icon: Icons.forum_outlined,
                text: 'Bạn chưa trò chuyện với trợ lý AI lần nào. Học xong một bài rồi thử nhé!',
              )
            : Builder(
                builder: (context) {
                  final pad = MediaQuery.paddingOf(context);
                  return ListView.separated(
                    padding: EdgeInsets.fromLTRB(16, pad.top + 12, 16, pad.bottom + 24),
                    itemCount: items.length + 1,
                    separatorBuilder: (_, i) => SizedBox(height: i == 0 ? 0 : 10),
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        return const GrammarReviewCard(padding: EdgeInsets.only(bottom: 10));
                      }
                      final conv = items[i - 1];
                      final title = titles[conv.lessonId] ?? 'Trò chuyện tự do';
                      return _ConversationTile(
                        conversation: conv,
                        title: title,
                        onTap: () => _open(context, ref, conv, title),
                      );
                    },
                  );
                },
              ),
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  final AiConversation conversation;
  final String title;
  final VoidCallback onTap;

  const _ConversationTile({required this.conversation, required this.title, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final score = conversation.overallScore;
    return GlassCard(
      key: Key('conversation-${conversation.id}'),
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      borderRadius: BorderRadius.circular(22),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(
                  [
                    if (conversation.createdAt != null) _dateLabel(conversation.createdAt!),
                    '${conversation.turnCount}/${conversation.maxTurns} lượt',
                    if (!conversation.isCompleted) 'Đang dở, chạm để học tiếp',
                  ].join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          if (conversation.isCompleted && score != null)
            Text(
              '${score.round()}',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: scoreColor(score.round())),
            ),
          const SizedBox(width: 4),
          Icon(CupertinoIcons.chevron_forward, size: 16, color: theme.colorScheme.onSurfaceVariant),
        ],
      ),
    );
  }
}

String _dateLabel(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
}
