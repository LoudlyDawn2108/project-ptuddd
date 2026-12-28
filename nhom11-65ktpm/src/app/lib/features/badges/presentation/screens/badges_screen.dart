import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/glass.dart';
import '../../domain/badges.dart';
import '../badges_providers.dart';
import '../widgets/badge_unlock_dialog.dart';

/// Màn hình bộ sưu tập huy hiệu thành tích (`/badges`).
class BadgesScreen extends ConsumerStatefulWidget {
  const BadgesScreen({super.key});

  @override
  ConsumerState<BadgesScreen> createState() => _BadgesScreenState();
}

class _BadgesScreenState extends ConsumerState<BadgesScreen> {
  BadgeCategory? _selectedCategory;
  bool _dialogVisible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowUnlockDialog());
  }

  void _maybeShowUnlockDialog() {
    if (!mounted || _dialogVisible) return;
    final unseen = ref.read(unseenUnlockedBadgesProvider);
    if (unseen.isEmpty) return;

    _dialogVisible = true;
    final ids = unseen.map((status) => status.badge.id).toList();
    unawaited(ref.read(seenBadgeIdsProvider.notifier).markSeen(ids));

    showBadgeUnlockDialog(
      context,
      badge: unseen.first,
      additionalBadges: unseen.skip(1).toList(),
    ).whenComplete(() {
      if (mounted) {
        _dialogVisible = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final badgesAsync = ref.watch(badgesProvider);
    ref.listen<List<BadgeStatus>>(unseenUnlockedBadgesProvider, (_, next) {
      if (next.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _maybeShowUnlockDialog(),
        );
      }
    });

    return GlassScaffold(
      appBar: const GlassAppBar(title: Text('Bộ Sưu Tập Huy Hiệu')),
      body: badgesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _BadgesErrorView(
          onRetry: () => ref.invalidate(badgeLessonsProvider),
        ),
        data: (allBadges) => _BadgesContent(
          allBadges: allBadges,
          selectedCategory: _selectedCategory,
          onSelectCategory: (cat) => setState(() => _selectedCategory = cat),
          onTapBadge: (status) => _onTapBadge(context, status),
        ),
      ),
    );
  }

  void _onTapBadge(BuildContext context, BadgeStatus status) {
    if (status.isUnlocked) {
      showBadgeUnlockDialog(context, badge: status);
      return;
    }
    showDialog<void>(
      context: context,
      builder: (dialogContext) => _LockedBadgeDetailDialog(
        status: status,
        onClose: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }
}

class _BadgesContent extends StatelessWidget {
  final List<BadgeStatus> allBadges;
  final BadgeCategory? selectedCategory;
  final ValueChanged<BadgeCategory?> onSelectCategory;
  final ValueChanged<BadgeStatus> onTapBadge;

  const _BadgesContent({
    required this.allBadges,
    required this.selectedCategory,
    required this.onSelectCategory,
    required this.onTapBadge,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pad = MediaQuery.paddingOf(context);
    final unlockedTotal = allBadges.where((b) => b.isUnlocked).length;

    final filtered = selectedCategory == null
        ? allBadges
        : allBadges.where((b) => b.badge.category == selectedCategory).toList();
    final unlocked = filtered.where((b) => b.isUnlocked).toList();
    final locked = filtered.where((b) => !b.isUnlocked).toList();

    return CustomScrollView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(16, pad.top + 8, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                EntranceAnimation(
                  child: _BadgesSummaryCard(
                    unlockedCount: unlockedTotal,
                    totalCount: allBadges.length,
                  ),
                ),
                const SizedBox(height: 16),
                EntranceAnimation(
                  index: 1,
                  child: _CategoryFilterRow(
                    selected: selectedCategory,
                    onSelect: onSelectCategory,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (unlocked.isNotEmpty) ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
            sliver: SliverToBoxAdapter(
              child: Text(
                'Đã Mở Khoá (${unlocked.length})',
                style: theme.textTheme.titleLarge,
              ),
            ),
          ),
          _BadgeSliverGrid(
            badges: unlocked,
            baseIndex: 2,
            onTapBadge: onTapBadge,
          ),
        ],
        if (locked.isNotEmpty) ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
            sliver: SliverToBoxAdapter(
              child: Text(
                'Đang Thực Hiện (${locked.length})',
                style: theme.textTheme.titleLarge,
              ),
            ),
          ),
          _BadgeSliverGrid(
            badges: locked,
            baseIndex: 2 + unlocked.length,
            onTapBadge: onTapBadge,
          ),
        ],
        SliverPadding(padding: EdgeInsets.only(bottom: pad.bottom + 24)),
      ],
    );
  }
}

class _BadgesSummaryCard extends StatelessWidget {
  final int unlockedCount;
  final int totalCount;

  const _BadgesSummaryCard({
    required this.unlockedCount,
    required this.totalCount,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ratio = totalCount == 0 ? 0.0 : unlockedCount / totalCount;

    return GlassCard(
      thick: true,
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          const CookieIcon(
            icon: Icons.emoji_events_outlined,
            color: AppColors.clay,
            size: 60,
            lobes: 12,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Thành Tích Học Tập', style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  '$unlockedCount / $totalCount huy hiệu đã mở khoá',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(100),
                  child: LinearProgressIndicator(
                    value: ratio.clamp(0.0, 1.0),
                    minHeight: 8,
                    color: AppColors.clayDeep,
                    backgroundColor: theme.colorScheme.outlineVariant
                        .withValues(alpha: 0.35),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryFilterRow extends StatelessWidget {
  final BadgeCategory? selected;
  final ValueChanged<BadgeCategory?> onSelect;

  const _CategoryFilterRow({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          _FilterPill(
            label: 'Tất cả',
            selected: selected == null,
            onTap: () => onSelect(null),
          ),
          for (final category in BadgeCategory.values) ...[
            const SizedBox(width: 8),
            _FilterPill(
              label: category.label,
              selected: selected == category,
              onTap: () => onSelect(category),
            ),
          ],
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Pressable(
      onTap: onTap,
      pressedScale: 0.94,
      child: GlassSurface(
        borderRadius: BorderRadius.circular(100),
        tint: selected ? scheme.primary.withValues(alpha: 0.88) : null,
        shadow: selected,
        shadowScale: 0.5,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? scheme.onPrimary : scheme.onSurface,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

class _BadgeSliverGrid extends StatelessWidget {
  final List<BadgeStatus> badges;
  final int baseIndex;
  final ValueChanged<BadgeStatus> onTapBadge;

  const _BadgeSliverGrid({
    required this.badges,
    required this.baseIndex,
    required this.onTapBadge,
  });

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 260,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          mainAxisExtent: MediaQuery.textScalerOf(context).scale(118) + 110,
        ),
        delegate: SliverChildBuilderDelegate((context, i) {
          final status = badges[i];
          return EntranceAnimation(
            index: baseIndex + i,
            child: _BadgeCard(
              status: status,
              onTap: () => onTapBadge(status),
            ),
          );
        }, childCount: badges.length),
      ),
    );
  }
}

class _BadgeCard extends StatelessWidget {
  final BadgeStatus status;
  final VoidCallback onTap;

  const _BadgeCard({required this.status, required this.onTap});

  int _lobesFor(BadgeCategory category) => switch (category) {
    BadgeCategory.streak => 9,
    BadgeCategory.writing => 12,
    BadgeCategory.vocabulary => 6,
    BadgeCategory.pronunciation => 9,
    BadgeCategory.milestone => 12,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final def = status.badge;
    final unlocked = status.isUnlocked;

    final cardTint = unlocked
        ? def.color.withValues(alpha: isDark ? 0.16 : 0.10)
        : null;

    return GlassCard(
      key: ValueKey('badge-card-${def.id}'),
      onTap: onTap,
      tint: cardTint,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CookieIcon(
                icon: def.icon,
                color: unlocked
                    ? def.color
                    : theme.colorScheme.outline.withValues(alpha: 0.7),
                size: 52,
                lobes: _lobesFor(def.category),
              ),
              const Spacer(),
              if (unlocked)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: ShapeDecoration(
                    shape: const StadiumBorder(),
                    color: def.color.withValues(alpha: isDark ? 0.28 : 0.16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.verified_rounded,
                        size: 14,
                        color: isDark
                            ? Color.lerp(def.color, Colors.white, 0.3)
                            : def.color,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Đạt',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: isDark
                              ? Color.lerp(def.color, Colors.white, 0.3)
                              : def.color,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Icon(
                  Icons.lock_outline_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            def.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              color: unlocked
                  ? theme.colorScheme.onSurface
                  : theme.colorScheme.onSurface.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            def.description,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const Spacer(),
          if (unlocked)
            Row(
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  size: 14,
                  color: isDark
                      ? Color.lerp(def.color, Colors.white, 0.3)
                      : def.color,
                ),
                const SizedBox(width: 4),
                Text(
                  'Đã mở khoá',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isDark
                        ? Color.lerp(def.color, Colors.white, 0.3)
                        : def.color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(100),
                  child: LinearProgressIndicator(
                    value: status.progress,
                    minHeight: 6,
                    color: def.color,
                    backgroundColor: theme.colorScheme.outlineVariant
                        .withValues(alpha: 0.35),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tiến độ ${status.progressPercent}%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _LockedBadgeDetailDialog extends StatelessWidget {
  final BadgeStatus status;
  final VoidCallback onClose;

  const _LockedBadgeDetailDialog({
    required this.status,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final def = status.badge;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: EntranceAnimation(
        fromScale: 0.88,
        offset: const Offset(0, 16),
        child: GlassCard(
          thick: true,
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
          borderRadius: const BorderRadius.all(
            Radius.circular(AppTheme.radiusLarge),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CookieIcon(
                icon: def.icon,
                color: theme.colorScheme.outline,
                size: 76,
                lobes: 9,
              ),
              const SizedBox(height: 14),
              Text(
                def.title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                def.description,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(100),
                child: LinearProgressIndicator(
                  value: status.progress,
                  minHeight: 8,
                  color: def.color,
                  backgroundColor: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.35,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Đã hoàn thành ${status.progressPercent}%',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              GlassButton(label: 'Đóng', expand: true, onPressed: onClose),
            ],
          ),
        ),
      ),
    );
  }
}

class _BadgesErrorView extends StatelessWidget {
  final VoidCallback onRetry;

  const _BadgesErrorView({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: GlassCard(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CookieIcon(
                icon: CupertinoIcons.exclamationmark_circle,
                color: AppColors.errorRed,
                size: 76,
              ),
              const SizedBox(height: 16),
              Text(
                'Không tải được danh sách huy hiệu',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                'Vui lòng thử lại sau ít phút.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              GlassButton(
                label: 'Thử lại',
                prominent: true,
                onPressed: onRetry,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
