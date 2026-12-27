import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../application/local_account_data.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/contracts/auth_repository.dart';
import '../../../../core/contracts/pronunciation_scorer.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/glass.dart';
import '../../../notifications/notification_scheduler_logic.dart';
import '../../../notifications/notification_service.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _loggingOut = false;

  Future<void> _toggleDailyReminder(bool enabled) async {
    final ok = await ref
        .read(notificationSettingsProvider.notifier)
        .setDailyReminderEnabled(enabled);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng cấp quyền thông báo trong cài đặt thiết bị để bật nhắc học.'),
        ),
      );
    }
  }

  Future<void> _toggleStreakWarning(bool enabled) async {
    final ok = await ref
        .read(notificationSettingsProvider.notifier)
        .setStreakWarningEnabled(enabled);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng cấp quyền thông báo trong cài đặt thiết bị để bật cảnh báo Streak.'),
        ),
      );
    }
  }

  Future<void> _pickReminderTime(String currentReminderTime) async {
    final parsed = parseReminderTime(currentReminderTime);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: parsed.hour, minute: parsed.minute),
    );
    if (picked == null || !mounted) return;
    final formatted =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    await ref.read(notificationSettingsProvider.notifier).setReminderTime(formatted);

    final user = ref.read(currentUserProvider).asData?.value;
    if (user != null) {
      try {
        await ref.read(authRepositoryProvider).updateProfile(reminderTime: formatted);
        ref.invalidate(currentUserProvider);
      } catch (_) {
        // Nếu offline vẫn giữ giờ nhắc đã lưu trên máy.
      }
    }
  }

  Future<void> _logout() async {
    if (_loggingOut) return;
    setState(() => _loggingOut = true);
    try {
      final accountData = ref.read(localAccountDataProvider);
      final unsent = await accountData.flushPending();
      if (!mounted) return;
      if (unsent > 0 && !await _confirmLosing(unsent)) return;
      await ref.read(authRepositoryProvider).logout();
      await accountData.clear();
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

  Future<bool> _confirmLosing(int unsent) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Còn kết quả chưa đồng bộ'),
        content: Text(
          '$unsent kết quả học chưa gửi được lên máy chủ vì đang mất kết nối. '
          'Đăng xuất bây giờ sẽ mất các kết quả này.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Ở lại')),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Vẫn đăng xuất')),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scoringMode = ref.watch(scoringModeProvider);
    final notifSettings = ref.watch(notificationSettingsProvider);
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
                child: Text('Thông Báo Nhắc Học', style: theme.textTheme.titleLarge),
              ),
              const SizedBox(height: 10),
              EntranceAnimation(
                index: 5,
                child: GlassCard(
                  thick: true,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _NotificationToggleRow(
                        icon: CupertinoIcons.bell,
                        color: AppColors.clay,
                        title: 'Nhắc Học Hằng Ngày',
                        subtitle: 'Nhắc lúc ${notifSettings.reminderTime} mỗi ngày',
                        switchKey: const Key('settings-daily-reminder-switch'),
                        value: notifSettings.dailyReminderEnabled,
                        onChanged: _toggleDailyReminder,
                        trailingAction: Pressable(
                          key: const Key('settings-reminder-time-btn'),
                          onTap: () => _pickReminderTime(notifSettings.reminderTime),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: ShapeDecoration(
                              color: theme.colorScheme.primary.withValues(alpha: 0.14),
                              shape: const StadiumBorder(),
                            ),
                            child: Text(
                              notifSettings.reminderTime,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Divider(height: 1, color: theme.colorScheme.outlineVariant),
                      const SizedBox(height: 10),
                      _NotificationToggleRow(
                        icon: CupertinoIcons.flame,
                        color: AppColors.warningOrange,
                        title: 'Cảnh Báo Giữ Streak',
                        subtitle: 'Nhắc lúc 20:00 nếu hôm nay bạn chưa học bài nào',
                        switchKey: const Key('settings-streak-warning-switch'),
                        value: notifSettings.streakWarningEnabled,
                        onChanged: _toggleStreakWarning,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              EntranceAnimation(
                index: 6,
                child: Text('Giới Thiệu', style: theme.textTheme.titleLarge),
              ),
              const SizedBox(height: 10),
              EntranceAnimation(
                index: 7,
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

class _NotificationToggleRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final Key switchKey;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Widget? trailingAction;

  const _NotificationToggleRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.switchKey,
    required this.value,
    required this.onChanged,
    this.trailingAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        CookieIcon(icon: icon, color: color, size: 42, lobes: 9),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(child: Text(title, style: theme.textTheme.titleSmall)),
                  if (trailingAction != null) ...[
                    const SizedBox(width: 8),
                    trailingAction!,
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Switch(
          key: switchKey,
          value: value,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
