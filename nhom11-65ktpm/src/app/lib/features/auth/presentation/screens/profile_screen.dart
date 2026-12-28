import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/contracts/auth_repository.dart';
import '../../../../core/contracts/models/user_profile.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/glass.dart';
import '../auth_validators.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/avatar_badge.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _displayNameController = TextEditingController();
  final _avatarUrlController = TextEditingController();

  UserProfile? _syncedUser;
  int _dailyGoalMinutes = 15;
  String? _reminderTime;
  bool _saving = false;
  bool _forceResync = false;
  String? _error;

  @override
  void dispose() {
    _fullNameController.dispose();
    _displayNameController.dispose();
    _avatarUrlController.dispose();
    super.dispose();
  }

  void _syncFromUser(UserProfile user) {
    if (_syncedUser != null && _syncedUser!.id == user.id && !_forceResync) return;
    _syncedUser = user;
    _forceResync = false;
    _fullNameController.text = user.fullName;
    _displayNameController.text = user.displayName ?? '';
    _avatarUrlController.text = user.avatarUrl ?? '';
    _dailyGoalMinutes = user.dailyGoalMinutes.clamp(5, 240);
    _reminderTime = user.reminderTime;
  }

  Future<void> _pickReminderTime() async {
    final initial = _parseTimeOfDay(_reminderTime);
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null || !mounted) return;
    setState(() {
      _reminderTime = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    });
  }

  TimeOfDay _parseTimeOfDay(String? hhmm) {
    if (hhmm == null) return const TimeOfDay(hour: 20, minute: 0);
    final parts = hhmm.split(':');
    if (parts.length == 2) {
      final h = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      if (h != null && m != null && h >= 0 && h < 24 && m >= 0 && m < 60) {
        return TimeOfDay(hour: h, minute: m);
      }
    }
    return const TimeOfDay(hour: 20, minute: 0);
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final display = _displayNameController.text.trim();
      final avatar = _avatarUrlController.text.trim();
      await ref.read(authRepositoryProvider).updateProfile(
        fullName: _fullNameController.text.trim(),
        displayName: display,
        clearDisplayName: display.isEmpty,
        avatarUrl: avatar,
        clearAvatarUrl: avatar.isEmpty,
        dailyGoalMinutes: _dailyGoalMinutes,
        reminderTime: _reminderTime,
        clearReminderTime: _reminderTime == null,
      );
      _forceResync = true;
      ref.invalidate(currentUserProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã lưu thay đổi hồ sơ')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = AuthValidators.errorMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final userAsync = ref.watch(currentUserProvider);
    return GlassScaffold(
      appBar: GlassAppBar(
        title: const Text('Hồ Sơ Cá Nhân'),
        actions: [
          GlassIconButton(
            key: const Key('profile-settings-btn'),
            icon: CupertinoIcons.gear,
            tooltip: 'Cài đặt',
            onPressed: () => context.push(AppConstants.settingsRoute),
          ),
        ],
      ),
      body: Builder(
        builder: (context) {
          final pad = MediaQuery.paddingOf(context);
          return userAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => _buildStateCard(
              context,
              icon: CupertinoIcons.wifi_slash,
              color: AppColors.errorRed,
              title: 'Không Tải Được Hồ Sơ',
              message: AuthValidators.errorMessage(e),
              actionLabel: 'Thử lại',
              onAction: () => ref.invalidate(currentUserProvider),
            ),
            data: (user) {
              if (user == null) {
                return _buildStateCard(
                  context,
                  icon: CupertinoIcons.person_crop_circle,
                  color: AppColors.primary,
                  title: 'Bạn Chưa Đăng Nhập',
                  message: 'Đăng nhập để chỉnh sửa hồ sơ cá nhân và đồng bộ tiến độ học tập.',
                  actionLabel: 'Đăng Nhập',
                  onAction: () => context.push(AppConstants.loginRoute),
                  secondaryLabel: 'Mở Cài Đặt',
                  onSecondary: () => context.push(AppConstants.settingsRoute),
                );
              }
              _syncFromUser(user);
              return _buildProfileBody(context, user, pad);
            },
          );
        },
      ),
    );
  }

  Widget _buildStateCard(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String message,
    required String actionLabel,
    required VoidCallback onAction,
    String? secondaryLabel,
    VoidCallback? onSecondary,
  }) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: GlassCard(
            thick: true,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CookieIcon(icon: icon, color: color, size: 84),
                const SizedBox(height: 18),
                Text(title, textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
                const SizedBox(height: 8),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 20),
                GlassButton(label: actionLabel, prominent: true, expand: true, onPressed: onAction),
                if (secondaryLabel != null && onSecondary != null) ...[
                  const SizedBox(height: 10),
                  GlassButton(label: secondaryLabel, expand: true, onPressed: onSecondary),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProfileBody(BuildContext context, UserProfile user, EdgeInsets pad) {
    final theme = Theme.of(context);
    final selectedAvatar = _avatarUrlController.text.trim().isEmpty ? null : _avatarUrlController.text.trim();
    return ListView(
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      padding: EdgeInsets.fromLTRB(16, pad.top + 12, 16, pad.bottom + 28),
      children: [
        EntranceAnimation(
          child: GlassCard(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                UserAvatarBadge(avatarUrl: selectedAvatar, name: user.shownName, size: 72),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user.shownName, style: theme.textTheme.titleLarge),
                      const SizedBox(height: 2),
                      Text(
                        user.email,
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _InfoPill(label: levelLabel(user.level), color: AppColors.sky),
                          _InfoPill(label: '${user.xpTotal} XP', color: AppColors.clay),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        EntranceAnimation(
          index: 1,
          child: GlassCard(
            thick: true,
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Thông Tin Cá Nhân', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 14),
                  if (_error != null) ...[
                    AuthMessageBanner(message: _error!),
                    const SizedBox(height: 14),
                  ],
                  TextFormField(
                    key: const Key('profile-full-name'),
                    controller: _fullNameController,
                    enabled: !_saving,
                    textCapitalization: TextCapitalization.words,
                    validator: AuthValidators.fullName,
                    decoration: const InputDecoration(
                      labelText: 'Họ và tên',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const Key('profile-display-name'),
                    controller: _displayNameController,
                    enabled: !_saving,
                    maxLength: 60,
                    decoration: const InputDecoration(
                      labelText: 'Tên hiển thị (bảng xếp hạng)',
                      prefixIcon: Icon(Icons.alternate_email),
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text('Ảnh Đại Diện', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final preset in kAvatarPresets)
                        Pressable(
                          onTap: _saving
                              ? null
                              : () => setState(() {
                                  _avatarUrlController.text = preset.id;
                                }),
                          child: AnimatedContainer(
                            duration: AppMotion.short,
                            padding: const EdgeInsets.all(6),
                            decoration: ShapeDecoration(
                              color: selectedAvatar == preset.id
                                  ? preset.color.withValues(alpha: 0.2)
                                  : Colors.transparent,
                              shape: RoundedSuperellipseBorder(
                                borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                                side: BorderSide(
                                  color: selectedAvatar == preset.id
                                      ? preset.color
                                      : theme.colorScheme.outlineVariant,
                                  width: selectedAvatar == preset.id ? 2 : 1,
                                ),
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                UserAvatarBadge(avatarUrl: preset.id, name: preset.label, size: 44),
                                const SizedBox(height: 4),
                                Text(preset.label, style: theme.textTheme.labelSmall),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('profile-avatar-url'),
                    controller: _avatarUrlController,
                    enabled: !_saving,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: 'URL ảnh đại diện (tuỳ chọn)',
                      prefixIcon: const Icon(Icons.image_outlined),
                      suffixIcon: _avatarUrlController.text.isNotEmpty
                          ? IconButton(
                              tooltip: 'Xoá ảnh đại diện',
                              icon: const Icon(Icons.close),
                              onPressed: _saving
                                  ? null
                                  : () => setState(() {
                                      _avatarUrlController.clear();
                                    }),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Mục Tiêu Hàng Ngày', style: theme.textTheme.titleSmall),
                      Text(
                        '$_dailyGoalMinutes phút',
                        key: const Key('profile-goal-label'),
                        style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
                      ),
                    ],
                  ),
                  Slider(
                    key: const Key('profile-goal-slider'),
                    value: _dailyGoalMinutes.toDouble(),
                    min: 5,
                    max: 240,
                    divisions: 47,
                    label: '$_dailyGoalMinutes phút',
                    onChanged: _saving ? null : (v) => setState(() => _dailyGoalMinutes = v.round()),
                  ),
                  const SizedBox(height: 10),
                  Text('Nhắc Học Hàng Ngày', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  GlassCard(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                    onTap: _saving ? null : _pickReminderTime,
                    child: Row(
                      children: [
                        const Icon(CupertinoIcons.bell, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _reminderTime != null ? 'Nhắc lúc $_reminderTime' : 'Chưa đặt giờ nhắc',
                            key: const Key('profile-reminder-text'),
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                        if (_reminderTime != null)
                          IconButton(
                            key: const Key('profile-reminder-clear'),
                            tooltip: 'Tắt nhắc nhở',
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: _saving ? null : () => setState(() => _reminderTime = null),
                          ),
                        Icon(CupertinoIcons.chevron_forward, size: 16, color: theme.colorScheme.onSurfaceVariant),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  GlassButton(
                    key: const Key('profile-save-btn'),
                    label: _saving ? 'Đang lưu...' : 'Lưu Thay Đổi',
                    icon: _saving ? null : Icons.check_rounded,
                    prominent: true,
                    expand: true,
                    onPressed: _saving ? null : _save,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        EntranceAnimation(
          index: 2,
          child: GlassCard(
            onTap: () => context.push(AppConstants.settingsRoute),
            child: Row(
              children: [
                const CookieIcon(icon: CupertinoIcons.gear, color: AppColors.cactus, lobes: 9),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Cài Đặt Ứng Dụng', style: theme.textTheme.titleMedium),
                      Text(
                        'Chế độ chấm phát âm & đăng xuất',
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Icon(CupertinoIcons.chevron_forward, size: 18, color: theme.colorScheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _InfoPill extends StatelessWidget {
  final String label;
  final Color color;

  const _InfoPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      borderRadius: BorderRadius.circular(100),
      shadow: false,
      tint: color.withValues(alpha: 0.14),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
