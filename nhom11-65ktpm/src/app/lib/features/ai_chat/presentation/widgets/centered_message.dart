import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass.dart';

/// Thẻ thông báo giữa màn hình: danh sách trống, lỗi mạng, cần đăng nhập.
class CenteredMessage extends StatelessWidget {
  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  const CenteredMessage({super.key, required this.icon, required this.text, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: GlassCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CookieIcon(icon: icon, color: AppColors.primary, size: 72),
                const SizedBox(height: 14),
                Text(text, textAlign: TextAlign.center),
                if (actionLabel != null) ...[
                  const SizedBox(height: 16),
                  GlassButton(label: actionLabel!, prominent: true, onPressed: onAction),
                ],
              ],
            ),
          ),
        ),
      );
}
