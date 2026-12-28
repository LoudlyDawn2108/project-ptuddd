import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass.dart';
import '../../application/grammar_review_provider.dart';
import 'chat_bubbles.dart' show hanziFontFallback;

/// Gợi ý ôn điểm ngữ pháp hay sai, dùng ở Trang chủ, tổng kết và lịch sử trò chuyện.
/// Không có gì để ôn (hoặc chưa tải được) thì không chiếm chỗ.
class GrammarReviewCard extends ConsumerWidget {
  final EdgeInsets padding;

  const GrammarReviewCard({super.key, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(grammarReviewProvider).value ?? const [];
    if (items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: GlassCard(
        key: const Key('grammar-review-card'),
        onTap: () => context.push(AppConstants.grammarReviewRoute),
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const CookieIcon(icon: Icons.rule, color: AppColors.primary, size: 46, lobes: 8),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Ngữ pháp hay sai cần ôn', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    items.take(2).map((i) => i.title).join(' · ') +
                        (items.length > 2 ? ' và ${items.length - 2} điểm khác' : ''),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontFamilyFallback: hanziFontFallback,
                    ),
                  ),
                ],
              ),
            ),
            Icon(CupertinoIcons.chevron_forward, size: 18, color: theme.colorScheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
