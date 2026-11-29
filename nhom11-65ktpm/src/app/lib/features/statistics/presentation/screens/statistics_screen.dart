import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass.dart';
import '../statistics_providers.dart';
import '../widgets/contribution_heatmap.dart';
import '../widgets/statistics_summary_cards.dart';
import '../widgets/tone_accuracy_radar.dart';
import '../widgets/weekly_minutes_chart.dart';

class StatisticsScreen extends ConsumerWidget {
  const StatisticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(statisticsProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return GlassScaffold(
      appBar: GlassAppBar(
        title: const Text('Thống Kê Tiến Độ'),
        actions: [
          GlassIconButton(
            icon: CupertinoIcons.refresh,
            tooltip: 'Làm mới',
            onPressed: () => ref.invalidate(statisticsProvider),
          ),
        ],
      ),
      body: Builder(
        builder: (context) {
          final pad = MediaQuery.paddingOf(context);
          return statsAsync.when(
            skipLoadingOnReload: true,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: EntranceAnimation(
                  child: GlassCard(
                    padding: const EdgeInsets.fromLTRB(24, 32, 24, 28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CookieIcon(
                          icon: CupertinoIcons.wifi_slash,
                          color: AppColors.cactus,
                          size: 88,
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Không tải được thống kê',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Kiểm tra lại kết nối hoặc thử tải lại dữ liệu.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 20),
                        GlassButton(
                          label: 'Thử lại',
                          icon: Icons.refresh_rounded,
                          prominent: true,
                          onPressed: () => ref.invalidate(statisticsProvider),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            data: (stats) {
              if (stats.isEmpty) {
                return Center(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      24,
                      pad.top + 16,
                      24,
                      pad.bottom + 24,
                    ),
                    child: EntranceAnimation(
                      child: GlassCard(
                        key: const Key('statistics-empty-state'),
                        padding: const EdgeInsets.fromLTRB(24, 32, 24, 28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CookieIcon(
                              icon: Icons.insights_outlined,
                              color: AppColors.cactus,
                              size: 88,
                            ),
                            const SizedBox(height: 20),
                            Text(
                              'Chưa Có Dữ Liệu Học Tập',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Hoàn thành bài học, ôn flashcard, luyện phát âm hoặc viết chữ Hán để xem biểu đồ tiến độ tại đây.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }

              return ListView(
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                padding: EdgeInsets.fromLTRB(
                  16,
                  pad.top + 8,
                  16,
                  pad.bottom + 28,
                ),
                children: [
                  EntranceAnimation(
                    index: 0,
                    child: StatisticsSummarySection(stats: stats),
                  ),
                  const SizedBox(height: 16),
                  EntranceAnimation(
                    index: 1,
                    child: WeeklyMinutesChartCard(
                      weeklyMinutes: stats.weeklyMinutes,
                    ),
                  ),
                  const SizedBox(height: 16),
                  EntranceAnimation(
                    index: 2,
                    child: ToneAccuracyRadarCard(
                      toneAccuracy: stats.toneAccuracy,
                    ),
                  ),
                  const SizedBox(height: 16),
                  EntranceAnimation(
                    index: 3,
                    child: ContributionHeatmapCard(
                      heatmapDays: stats.heatmapDays,
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
