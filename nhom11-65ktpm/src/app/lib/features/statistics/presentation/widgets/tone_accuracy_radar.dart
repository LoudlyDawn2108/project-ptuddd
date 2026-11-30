import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass.dart';
import '../../domain/statistics_calculator.dart';

class ToneAccuracyRadarCard extends StatelessWidget {
  final Map<String, double> toneAccuracy;

  const ToneAccuracyRadarCard({super.key, required this.toneAccuracy});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final values = [
      for (final key in StatisticsCalculator.toneKeys)
        (toneAccuracy[key] ?? 0.0).clamp(0.0, 100.0),
    ];
    final hasData = values.any((value) => value > 0);

    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CookieIcon(
                icon: Icons.graphic_eq_rounded,
                color: AppColors.cactus,
                size: 42,
                lobes: 12,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Độ Chính Xác Thanh Điệu',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Trung bình theo 4 thanh tiếng Trung (%)',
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
          if (!hasData)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'Chưa có dữ liệu chấm phát âm 4 thanh điệu.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else ...[
            SizedBox(
              height: 220,
              child: RadarChart(
                RadarChartData(
                  radarShape: RadarShape.polygon,
                  isMinValueAtCenter: true,
                  tickCount: 4,
                  titlePositionPercentageOffset: 0.16,
                  radarBackgroundColor: Colors.transparent,
                  borderData: FlBorderData(show: false),
                  radarBorderData: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.6),
                    width: 1.2,
                  ),
                  tickBorderData: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.4),
                    width: 1,
                  ),
                  gridBorderData: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.45),
                    width: 1,
                  ),
                  ticksTextStyle: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontSize: 10,
                  ),
                  titleTextStyle: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                  getTitle: (index, _) => RadarChartTitle(
                    text: 'Thanh ${index + 1}',
                  ),
                  dataSets: [
                    // Khung tham chiếu ẩn 0..100 giúp biểu đồ giữ đúng tỉ lệ phần trăm.
                    RadarDataSet(
                      fillColor: Colors.transparent,
                      borderColor: Colors.transparent,
                      borderWidth: 0,
                      entryRadius: 0,
                      dataEntries: const [
                        RadarEntry(value: 0),
                        RadarEntry(value: 100),
                        RadarEntry(value: 100),
                        RadarEntry(value: 100),
                      ],
                    ),
                    RadarDataSet(
                      fillColor: AppColors.cactus.withValues(alpha: 0.28),
                      borderColor: AppColors.cactus,
                      borderWidth: 2.5,
                      entryRadius: 4,
                      dataEntries: [
                        for (final value in values) RadarEntry(value: value),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < StatisticsCalculator.toneKeys.length; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.cactus.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: Text(
                      'Thanh ${i + 1}: ${values[i].round()}%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
