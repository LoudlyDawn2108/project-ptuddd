import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass.dart';
import '../../domain/statistics_calculator.dart';

class WeeklyMinutesChartCard extends StatelessWidget {
  final List<DailyStatPoint> weeklyMinutes;

  const WeeklyMinutesChartCard({super.key, required this.weeklyMinutes});

  static String _weekdayLabel(DateTime date) {
    switch (date.weekday) {
      case DateTime.monday:
        return 'T2';
      case DateTime.tuesday:
        return 'T3';
      case DateTime.wednesday:
        return 'T4';
      case DateTime.thursday:
        return 'T5';
      case DateTime.friday:
        return 'T6';
      case DateTime.saturday:
        return 'T7';
      case DateTime.sunday:
        return 'CN';
      default:
        return '';
    }
  }

  static String _shortDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final totalWeekMinutes = weeklyMinutes.fold<int>(
      0,
      (sum, item) => sum + item.minutes,
    );
    final maxMinutes = weeklyMinutes.fold<int>(
      0,
      (maxValue, item) => math.max(maxValue, item.minutes),
    );
    final chartMaxY = maxMinutes <= 0
        ? 15.0
        : math.max(10, ((maxMinutes * 1.25) / 5).ceil() * 5).toDouble();
    final yInterval = math.max(5.0, (chartMaxY / 3).ceilToDouble());

    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CookieIcon(
                icon: Icons.bar_chart_rounded,
                color: AppColors.cactus,
                size: 42,
                lobes: 9,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Thời Gian Học 7 Ngày Qua',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tổng $totalWeekMinutes phút trong tuần',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 190,
            child: BarChart(
              BarChartData(
                minY: 0,
                maxY: chartMaxY,
                alignment: BarChartAlignment.spaceAround,
                borderData: FlBorderData(show: false),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: yInterval,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: scheme.outlineVariant.withValues(alpha: 0.45),
                    strokeWidth: 1,
                    dashArray: [4, 4],
                  ),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: MediaQuery.textScalerOf(context).scale(26) + 8,
                      interval: yInterval,
                      getTitlesWidget: (value, meta) {
                        if (value > chartMaxY) return const SizedBox.shrink();
                        return SideTitleWidget(
                          meta: meta,
                          child: Text(
                            '${value.toInt()}p',
                            maxLines: 1,
                            softWrap: false,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: MediaQuery.textScalerOf(context).scale(20) + 8,
                      getTitlesWidget: (value, meta) {
                        final index = value.toInt();
                        if (index < 0 || index >= weeklyMinutes.length) {
                          return const SizedBox.shrink();
                        }
                        final isToday = index == weeklyMinutes.length - 1;
                        return SideTitleWidget(
                          meta: meta,
                          child: Text(
                            _weekdayLabel(weeklyMinutes[index].date),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: isToday
                                  ? AppColors.cactus
                                  : scheme.onSurfaceVariant,
                              fontWeight: isToday
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => scheme.surfaceContainerHighest,
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      if (groupIndex < 0 ||
                          groupIndex >= weeklyMinutes.length) {
                        return null;
                      }
                      final day = weeklyMinutes[groupIndex];
                      return BarTooltipItem(
                        '${_shortDate(day.date)}\n${day.minutes} phút · ${day.xp} XP',
                        theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurface,
                              fontWeight: FontWeight.w600,
                            ) ??
                            TextStyle(color: scheme.onSurface),
                      );
                    },
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < weeklyMinutes.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: weeklyMinutes[i].minutes.toDouble(),
                          width: 20,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(8),
                          ),
                          color: weeklyMinutes[i].minutes == 0
                              ? scheme.surfaceContainerHighest
                              : (i == weeklyMinutes.length - 1
                                    ? AppColors.cactus
                                    : AppColors.cactus.withValues(alpha: 0.72)),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
