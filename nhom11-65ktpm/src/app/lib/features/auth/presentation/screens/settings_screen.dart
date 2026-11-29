import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/contracts/auth_repository.dart';
import '../../../../core/contracts/pronunciation_scorer.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/glass.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _loggingOut = false;

  Future<void> _logout() async {
    if (_loggingOut) return;
    setState(() => _loggingOut = true);
    try {
      await ref.read(authRepositoryProvider).logout();
      ref.invalidate(currentUserProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã đăng xuất')),
      );
      context.go(AppConstants.homeRoute);
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scoringMode = ref.watch(scoringModeProvider);
    final user = ref.watch(currentUserProvider).asData?.value;

    return GlassScaffold(
      appBar: const GlassAppBar(title: Text('Cài Đặt')),
      body: Builder(
        builder: (context) {
          final pad = MediaQuery.paddingOf(context);
          return ListView(
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            padding: EdgeInsets.fromLTRB(16, pad.top + 12, 16, pad.bottom + 28),
            children: [
              EntranceAnimation(
                child: Text('Chấm Phát Âm', style: theme.textTheme.titleLarge),
              ),
              const SizedBox(height: 10),
              EntranceAnimation(
                index: 1,
                child: GlassCard(
                  thick: true,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ScoringModeOption(
                        key: const Key('scoring-mode-online'),
                        title: 'Ưu tiên Online',
                        subtitle: 'Chấm chi tiết từng âm tiết qua máy chủ; tự chuyển Offline khi mất mạng.',
                        icon: Icons.cloud_done_outlined,
                        color: AppColors.sky,
                        selected: scoringMode == ScoringMode.preferOnline,
                        onTap: () => ref.read(scoringModeProvider.notifier).set(ScoringMode.preferOnline),
                      ),
                      const SizedBox(height: 10),
                      _ScoringModeOption(
                        key: const Key('scoring-mode-offline'),
                        title: 'Luôn Offline',
                        subtitle: 'Chấm hoàn toàn trên thiết bị, không gửi âm thanh lên máy chủ.',
                        icon: Icons.offline_bolt_outlined,
                        color: AppColors.fig,
                        selected: scoringMode == ScoringMode.offlineOnly,
                        onTap: () => ref.read(scoringModeProvider.notifier).set(ScoringMode.offlineOnly),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              EntranceAnimation(
                index: 2,
                child: Text('Tài Khoản', style: theme.textTheme.titleLarge),
              ),
              const SizedBox(height: 10),
              EntranceAnimation(
                index: 3,
                child: GlassCard(
                  thick: true,
                  padding: const EdgeInsets.all(18),
                  child: user != null
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(user.shownName, style: theme.textTheme.titleMedium),
                            const SizedBox(height: 2),
                            Text(
                              user.email,
                              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                            ),
                            const SizedBox(height: 16),
                            GlassButton(
                              key: const Key('settings-logout-btn'),
                              label: _loggingOut ? 'Đang đăng xuất...' : 'Đăng Xuất',
                              icon: Icons.logout_rounded,
                              expand: true,
                              onPressed: _loggingOut ? null : _logout,
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Bạn đang học ở chế độ khách (chưa đăng nhập).',
                              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                            ),
                            const SizedBox(height: 14),
                            GlassButton(
                              key: const Key('settings-login-btn'),
                              label: 'Đăng Nhập',
                              icon: Icons.login_rounded,
                              prominent: true,
                              expand: true,
                              onPressed: () => context.push(AppConstants.loginRoute),
                            ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 24),
              EntranceAnimation(
                index: 4,
                child: Text('Giới Thiệu', style: theme.textTheme.titleLarge),
              ),
              const SizedBox(height: 10),
              EntranceAnimation(
                index: 5,
                child: GlassCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const CookieIcon(icon: CupertinoIcons.book, color: AppColors.primary, size: 44, lobes: 6),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${AppConstants.appName} v${AppConstants.appVersion}', style: theme.textTheme.titleMedium),
                                Text(
                                  'Ứng dụng học tiếng Trung cơ bản',
                                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Dữ liệu nét chữ Hán sử dụng bộ dữ liệu Make Me a Hanzi (Arphic Public License).',
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ScoringModeOption extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _ScoringModeOption({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Pressable(
      onTap: onTap,
      pressedScale: 0.97,
      child: AnimatedContainer(
        duration: AppMotion.short,
        padding: const EdgeInsets.all(14),
        decoration: ShapeDecoration(
          color: selected ? color.withValues(alpha: 0.12) : Colors.transparent,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
            side: BorderSide(
              color: selected ? color : theme.colorScheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
        ),
        child: Row(
          children: [
            CookieIcon(icon: icon, color: color, size: 42, lobes: 9),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
              color: selected ? color : theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
