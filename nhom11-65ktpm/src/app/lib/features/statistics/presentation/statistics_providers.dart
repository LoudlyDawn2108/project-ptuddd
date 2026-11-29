import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/contracts.dart';
import '../../../core/network/api_client.dart';
import '../domain/statistics_calculator.dart';

final statisticsCalculatorProvider = Provider<StatisticsCalculator>(
  (ref) => statisticsCalculator,
);

/// Tải thống kê từ `GET /api/me/statistics` khi đã đăng nhập & trực tuyến,
/// tự động rơi về tính từ `learningEventsProvider` khi ngoại tuyến hoặc chưa đăng nhập.
final statisticsProvider = FutureProvider<LearningStatistics>((ref) async {
  final calculator = ref.watch(statisticsCalculatorProvider);

  if (!AppConfig.fakeData) {
    UserProfile? user;
    try {
      user = await ref.watch(currentUserProvider.future);
    } catch (_) {
      user = null;
    }

    if (user != null) {
      try {
        final json = await ref.watch(apiClientProvider).get('/me/statistics');
        if (json is Map<String, dynamic>) {
          return LearningStatistics.fromJson(json);
        }
      } catch (_) {
        // Khi ngoại tuyến hoặc API tạm lỗi, tiếp tục tính từ dữ liệu trên máy.
      }
    }
  }

  final events = await ref.watch(learningEventsProvider.future);
  return calculator.compute(events);
});
