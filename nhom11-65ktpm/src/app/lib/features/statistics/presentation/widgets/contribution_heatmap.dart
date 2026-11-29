import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass.dart';
import '../../domain/statistics_calculator.dart';

class ContributionHeatmapCard extends StatefulWidget {
  final List<DailyStatPoint> heatmapDays;

  const ContributionHeatmapCard({super.key, required this.heatmapDays});

  @override
  State<ContributionHeatmapCard> createState() =>
      _ContributionHeatmapCardState();
}

class _ContributionHeatmapCardState extends State<ContributionHeatmapCard> {
  static const int _weeks = 12;
  static const int _daysPerWeek = 7;

  DailyStatPoint? _selectedDay;

  int _intensityLevel(DailyStatPoint point) {
    if (point.minutes <= 0 && point.xp <= 0) return 0;
    if (point.minutes < 5) return 1;
    if (point.minutes < 15) return 2;
    if (point.minutes < 30) return 3;
    return 4;
  }

  Color _cellColor(int level, ColorScheme scheme) {
    switch (level) {
      case 0:
        return scheme.surfaceContainerHighest.withValues(alpha: 0.65);
      case 1:
        return AppColors.cactus.withValues(alpha: 0.28);
      case 2:
        return AppColors.cactus.withValues(alpha: 0.50);
      case 3:
        return AppColors.cactus.withValues(alpha: 0.75);
      case 4:
      default:
        return AppColors.cactus;
    }
  }

  String _formatDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final days = widget.heatmapDays;
    final activeDaysCount = days
        .where((day) => day.minutes > 0 || day.xp > 0)
        .length;

    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CookieIcon(
                icon: Icons.calendar_view_month_rounded,
                color: AppColors.cactus,
                size: 42,
                lobes: 6,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hoạt Động 12 Tuần Qua',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$activeDaysCount / ${days.length} ngày có học',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 4.0;
              final availableWidth = constraints.maxWidth;
              final cellSize =
                  ((availableWidth - gap * (_weeks - 1)) / _weeks).clamp(
                    12.0,
                    28.0,
                  );

              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var week = 0; week < _weeks; week++) ...[
                      if (week > 0) const SizedBox(width: gap),
                      Column(
                        children: [
                          for (var day = 0; day < _daysPerWeek; day++) ...[
                            if (day > 0) const SizedBox(height: gap),
                            _buildCell(
                              index: week * _daysPerWeek + day,
                              days: days,
                              size: cellSize,
                              scheme: scheme,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _selectedDay == null
                    ? Text(
                        'Chạm vào ô để xem chi tiết ngày',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      )
                    : Text(
                        '${_formatDate(_selectedDay!.date)}: ${_selectedDay!.minutes} phút · ${_selectedDay!.xp} XP',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
              const SizedBox(width: 8),
              Text(
                'Ít',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 4),
              for (var level = 0; level <= 4; level++) ...[
                Container(
                  width: 11,
                  height: 11,
                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                  decoration: BoxDecoration(
                    color: _cellColor(level, scheme),
                    borderRadius: BorderRadius.circular(3),
                    border: level == 0
                        ? Border.all(
                            color: scheme.outlineVariant.withValues(alpha: 0.5),
                            width: 0.8,
                          )
                        : null,
                  ),
                ),
              ],
              const SizedBox(width: 4),
              Text(
                'Nhiều',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCell({
    required int index,
    required List<DailyStatPoint> days,
    required double size,
    required ColorScheme scheme,
  }) {
    if (index >= days.length) {
      return SizedBox.square(dimension: size);
    }
    final point = days[index];
    final level = _intensityLevel(point);
    final isSelected =
        _selectedDay != null && _selectedDay!.date == point.date;

    return Pressable(
      pressedScale: 0.86,
      semanticLabel:
          'Ngày ${_formatDate(point.date)}: ${point.minutes} phút, ${point.xp} XP',
      onTap: () => setState(() => _selectedDay = point),
      child: Container(
        key: ValueKey('heatmap-cell-$index'),
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: _cellColor(level, scheme),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: isSelected
                ? scheme.onSurface
                : (level == 0
                      ? scheme.outlineVariant.withValues(alpha: 0.5)
                      : Colors.transparent),
            width: isSelected ? 1.5 : 0.8,
          ),
        ),
      ),
    );
  }
}
