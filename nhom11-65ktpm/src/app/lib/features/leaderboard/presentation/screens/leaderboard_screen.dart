import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/contracts/auth_repository.dart';
import '../../../../core/contracts/models/user_profile.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass.dart';
import '../../../auth/presentation/widgets/avatar_badge.dart';
import '../../data/leaderboard_repository.dart';

class LeaderboardScreen extends ConsumerWidget {
  const LeaderboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(leaderboardPeriodProvider);
    final leaderboardAsync = ref.watch(leaderboardProvider);
    final currentUser = ref.watch(currentUserProvider).asData?.value;

    return GlassScaffold(
      appBar: GlassAppBar(
        title: const Text('Bảng Xếp Hạng'),
        actions: [
          GlassIconButton(
            key: const Key('leaderboard-refresh-btn'),
            icon: CupertinoIcons.refresh,
            tooltip: 'Làm mới',
            onPressed: () => ref.invalidate(leaderboardProvider),
          ),
        ],
      ),
      body: Builder(
        builder: (context) {
          final pad = MediaQuery.paddingOf(context);
          return leaderboardAsync.when(
            skipLoadingOnReload: true,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => _StateCard(
              key: const Key('leaderboard-error-state'),
              icon: CupertinoIcons.wifi_slash,
              color: AppColors.errorRed,
              title: 'Không Tải Được Bảng Xếp Hạng',
              message: 'Đã có lỗi khi tải dữ liệu xếp hạng. Vui lòng thử lại.',
              actionLabel: 'Thử lại',
              onAction: () => ref.invalidate(leaderboardProvider),
            ),
            data: (data) => ListView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              padding: EdgeInsets.fromLTRB(16, pad.top + 8, 16, pad.bottom + 28),
              children: [
                EntranceAnimation(
                  index: 0,
                  child: _PeriodSelector(
                    selected: period,
                    onSelect: (next) =>
                        ref.read(leaderboardPeriodProvider.notifier).select(next),
                  ),
                ),
                const SizedBox(height: 16),
                EntranceAnimation(
                  index: 1,
                  child: _MyRankCard(
                    user: currentUser,
                    myRank: data.myRank,
                    myXp: data.myXp,
                    period: data.period,
                    onLogin: () => context.push(AppConstants.loginRoute),
                  ),
                ),
                const SizedBox(height: 18),
                if (data.isOfflineFallback)
                  EntranceAnimation(
                    index: 2,
                    child: _InlineStateCard(
                      key: const Key('leaderboard-offline-state'),
                      icon: CupertinoIcons.wifi_slash,
                      color: AppColors.warningOrange,
                      title: 'Chưa Kết Nối Máy Chủ',
                      message:
                          'Không thể tải bảng xếp hạng lúc này. Kiểm tra kết nối mạng rồi thử lại nhé.',
                      actionLabel: 'Thử lại',
                      onAction: () => ref.invalidate(leaderboardProvider),
                    ),
                  )
                else if (data.top.isEmpty)
                  EntranceAnimation(
                    index: 2,
                    child: _InlineStateCard(
                      key: const Key('leaderboard-empty-state'),
                      icon: Icons.emoji_events_outlined,
                      color: AppColors.clay,
                      title: 'Chưa Có Dữ Liệu Xếp Hạng',
                      message:
                          'Hoàn thành bài học, ôn flashcard hoặc luyện phát âm để ghi danh lên bảng xếp hạng tuần này.',
                    ),
                  )
                else ...[
                  EntranceAnimation(
                    index: 2,
                    child: _TopThreePodium(
                      entries: data.top.take(3).toList(),
                      currentUserId: currentUser?.id,
                    ),
                  ),
                  if (data.top.length > 3) ...[
                    const SizedBox(height: 16),
                    EntranceAnimation(
                      index: 3,
                      child: _LeaderboardListCard(
                        entries: data.top.skip(3).toList(),
                        currentUserId: currentUser?.id,
                      ),
                    ),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PeriodSelector extends StatelessWidget {
  final LeaderboardPeriod selected;
  final ValueChanged<LeaderboardPeriod> onSelect;

  const _PeriodSelector({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return GlassSurface(
      thick: true,
      borderRadius: BorderRadius.circular(100),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (final period in LeaderboardPeriod.values)
            Expanded(
              child: Pressable(
                key: Key('leaderboard-period-${period.wire}'),
                pressedScale: 0.97,
                onTap: () => onSelect(period),
                child: AnimatedContainer(
                  duration: AppMotion.short,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: ShapeDecoration(
                    color: selected == period
                        ? scheme.primary
                        : Colors.transparent,
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    period.label,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: selected == period
                          ? scheme.onPrimary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MyRankCard extends StatelessWidget {
  final UserProfile? user;
  final int? myRank;
  final int? myXp;
  final LeaderboardPeriod period;
  final VoidCallback onLogin;

  const _MyRankCard({
    required this.user,
    required this.myRank,
    required this.myXp,
    required this.period,
    required this.onLogin,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (user == null || myRank == null) {
      return GlassCard(
        key: const Key('leaderboard-guest-banner'),
        thick: true,
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            const CookieIcon(
              icon: Icons.person_outline_rounded,
              color: AppColors.sky,
              size: 48,
              lobes: 9,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Bạn Chưa Đăng Nhập', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    'Đăng nhập để lưu điểm XP và xem thứ hạng của bạn trên bảng xếp hạng.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  GlassButton(
                    key: const Key('leaderboard-login-btn'),
                    label: 'Đăng Nhập',
                    icon: Icons.login_rounded,
                    prominent: true,
                    onPressed: onLogin,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return GlassCard(
      key: const Key('leaderboard-my-rank-card'),
      thick: true,
      tint: scheme.primary.withValues(alpha: 0.14),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: ShapeDecoration(
              color: scheme.primary,
              shape: const CookieBorder(lobes: 9),
            ),
            alignment: Alignment.center,
            child: Text(
              '#$myRank',
              style: theme.textTheme.titleSmall?.copyWith(
                color: scheme.onPrimary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          UserAvatarBadge(
            avatarUrl: user!.avatarUrl,
            name: user!.shownName,
            size: 46,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${user!.shownName} (Bạn)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  period == LeaderboardPeriod.week
                      ? 'Thứ hạng tuần này · ${levelLabel(user!.level)}'
                      : 'Thứ hạng toàn thời gian · ${levelLabel(user!.level)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _XpBadge(xp: myXp ?? 0, highlighted: true),
        ],
      ),
    );
  }
}

class _TopThreePodium extends StatelessWidget {
  final List<LeaderboardEntry> entries;
  final String? currentUserId;

  const _TopThreePodium({
    required this.entries,
    required this.currentUserId,
  });

  static Color _medalColor(int rank) {
    return switch (rank) {
      1 => AppColors.warningOrange,
      2 => AppColors.sky,
      _ => AppColors.kraft,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      key: const Key('leaderboard-top3'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Top Dẫn Đầu', style: theme.textTheme.titleLarge),
        const SizedBox(height: 12),
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _TopPodiumTile(
            entry: entries[i],
            accentColor: _medalColor(entries[i].rank),
            isMe: entries[i].userId == currentUserId,
            scheme: scheme,
          ),
        ],
      ],
    );
  }
}

class _TopPodiumTile extends StatelessWidget {
  final LeaderboardEntry entry;
  final Color accentColor;
  final bool isMe;
  final ColorScheme scheme;

  const _TopPodiumTile({
    required this.entry,
    required this.accentColor,
    required this.isMe,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      tint: isMe ? scheme.primary.withValues(alpha: 0.10) : null,
      child: Row(
        children: [
          CookieIcon(
            icon: entry.rank == 1
                ? Icons.workspace_premium_rounded
                : Icons.emoji_events_outlined,
            color: accentColor,
            size: 46,
            lobes: entry.rank == 1 ? 12 : 9,
          ),
          const SizedBox(width: 12),
          UserAvatarBadge(
            avatarUrl: entry.avatarUrl,
            name: entry.displayName,
            size: 44,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        entry.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 6),
                      Text(
                        '· Bạn',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Hạng #${entry.rank} · ${levelLabel(entry.level)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _XpBadge(xp: entry.xp, highlighted: entry.rank == 1),
        ],
      ),
    );
  }
}

class _LeaderboardListCard extends StatelessWidget {
  final List<LeaderboardEntry> entries;
  final String? currentUserId;

  const _LeaderboardListCard({
    required this.entries,
    required this.currentUserId,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Bảng Xếp Hạng', style: theme.textTheme.titleLarge),
        const SizedBox(height: 12),
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(
            children: [
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0)
                  Divider(height: 1, color: scheme.outlineVariant),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 34,
                        child: Text(
                          '#${entries[i].rank}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: entries[i].userId == currentUserId
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      UserAvatarBadge(
                        avatarUrl: entries[i].avatarUrl,
                        name: entries[i].displayName,
                        size: 38,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entries[i].userId == currentUserId
                                  ? '${entries[i].displayName} (Bạn)'
                                  : entries[i].displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: entries[i].userId == currentUserId
                                    ? scheme.primary
                                    : null,
                              ),
                            ),
                            Text(
                              levelLabel(entries[i].level),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _XpBadge(xp: entries[i].xp),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _XpBadge extends StatelessWidget {
  final int xp;
  final bool highlighted;

  const _XpBadge({required this.xp, this.highlighted = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: ShapeDecoration(
        color: highlighted
            ? scheme.primary.withValues(alpha: 0.16)
            : scheme.surfaceContainerHighest,
        shape: const StadiumBorder(),
      ),
      child: Text(
        '$xp XP',
        style: theme.textTheme.labelMedium?.copyWith(
          color: highlighted ? scheme.primary : scheme.onSurface,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _InlineStateCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _InlineStateCard({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CookieIcon(icon: icon, color: color, size: 84),
          const SizedBox(height: 18),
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
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 20),
            GlassButton(
              label: actionLabel!,
              icon: Icons.refresh_rounded,
              prominent: true,
              onPressed: onAction,
            ),
          ],
        ],
      ),
    );
  }
}

class _StateCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  const _StateCard({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Center(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, pad.top + 16, 24, pad.bottom + 24),
        child: _InlineStateCard(
          icon: icon,
          color: color,
          title: title,
          message: message,
          actionLabel: actionLabel,
          onAction: onAction,
        ),
      ),
    );
  }
}
