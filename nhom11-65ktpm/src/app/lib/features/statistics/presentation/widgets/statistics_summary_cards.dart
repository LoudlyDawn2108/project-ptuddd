import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass.dart';
import '../../domain/statistics_calculator.dart';

class StatisticsSummarySection extends StatelessWidget {
  final LearningStatistics stats;

  const StatisticsSummarySection({super.key, required this.stats});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              const CookieIcon(
                icon: Icons.insights_outlined,
                color: AppColors.cactus,
                size: 46,
                lobes: 9,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tổng Quan Tiến Độ',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${stats.xpTotal} XP · Chuỗi ${stats.currentStreak} ngày (kỷ lục ${stats.longestStreak})',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.cactus.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      CupertinoIcons.flame_fill,
                      size: 14,
                      color: AppColors.cactus,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${stats.currentStreak}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.cactus,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _SummaryMetricCard(
                  key: const Key('stat-card-hanzi'),
                  icon: Icons.brush_outlined,
                  value: '${stats.masteredHanziCount}',
                  label: 'Hán tự thuộc',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SummaryMetricCard(
                  key: const Key('stat-card-words'),
                  icon: Icons.style_outlined,
                  value: '${stats.learnedWordsCount}',
                  label: 'Từ đã học',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SummaryMetricCard(
                  key: const Key('stat-card-minutes'),
                  icon: CupertinoIcons.clock,
                  value: '${stats.totalMinutes}',
                  label: 'Tổng phút học',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SummaryMetricCard extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;

  const _SummaryMetricCard({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CookieIcon(
            icon: icon,
            color: AppColors.cactus,
            size: 38,
            lobes: 6,
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
