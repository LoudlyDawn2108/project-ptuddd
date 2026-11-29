import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/glass.dart';
import '../../domain/badges.dart';

/// Hiển thị hộp thoại chúc mừng khi người học mở khoá huy hiệu mới.
Future<void> showBadgeUnlockDialog(
  BuildContext context, {
  required BadgeStatus badge,
  List<BadgeStatus> additionalBadges = const [],
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => BadgeUnlockDialog(
      badge: badge,
      additionalBadges: additionalBadges,
      onClose: () => Navigator.of(dialogContext).pop(),
    ),
  );
}

/// Popup chúc mừng mở khoá huy hiệu với hiệu ứng lò xo và nút bấm [Pressable].
class BadgeUnlockDialog extends StatelessWidget {
  final BadgeStatus badge;
  final List<BadgeStatus> additionalBadges;
  final VoidCallback? onClose;

  const BadgeUnlockDialog({
    super.key,
    required this.badge,
    this.additionalBadges = const [],
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final def = badge.badge;
    final close = onClose ?? () => Navigator.of(context).maybePop();

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: EntranceAnimation(
        fromScale: 0.78,
        offset: const Offset(0, 24),
        child: GlassCard(
          thick: true,
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          borderRadius: const BorderRadius.all(
            Radius.circular(AppTheme.radiusLarge),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.auto_awesome, size: 16, color: def.color),
                  const SizedBox(width: 6),
                  Text(
                    'MỞ KHOÁ HUY HIỆU MỚI',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: def.color,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.45, end: 1.0),
                duration: AppMotion.long,
                curve: AppMotion.springBouncy,
                builder: (context, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: CookieIcon(
                  icon: def.icon,
                  color: def.color,
                  size: 92,
                  lobes: 12,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: def.color.withValues(alpha: 0.14),
                ),
                child: Text(
                  def.category.label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: def.color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                def.title,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                def.description,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (additionalBadges.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: ShapeDecoration(
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                    ),
                    color: theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.65,
                    ),
                  ),
                  child: Text(
                    '+${additionalBadges.length} huy hiệu mới khác: '
                    '${additionalBadges.map((b) => b.badge.title).join(', ')}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 22),
              GlassButton(
                key: const Key('badge-unlock-confirm'),
                label: 'Tuyệt vời!',
                icon: Icons.celebration_outlined,
                prominent: true,
                expand: true,
                onPressed: close,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
