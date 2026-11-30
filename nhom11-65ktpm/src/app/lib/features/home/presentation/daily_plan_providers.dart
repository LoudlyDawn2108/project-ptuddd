import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/contracts.dart';
import '../../../core/network/api_client.dart';
import '../domain/daily_plan.dart';

/// Cho phép test chèn thời gian cố định để kiểm thử lời chào sáng/chiều/tối.
final homeClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final dailyPlanProvider = FutureProvider<DailyPlanData>((ref) async {
  final now = ref.watch(homeClockProvider)();
  final user = await ref
      .watch(currentUserProvider.future)
      .then<UserProfile?>((u) => u, onError: (_, _) => null);
  final events =
      ref.watch(learningEventsProvider).asData?.value ?? const <LearningEvent>[];

  // Đọc độc lập từng nguồn: nguồn nào lỗi thì ẩn/fallback phần đó, không làm hỏng Trang chủ.
  PathNode? nextPathNode;
  String? nextStageLevel;
  var pathAvailable = true;
  try {
    final pathMap = await ref.watch(pathRepositoryProvider).loadPath();
    nextPathNode = pathMap.nextNode();
    for (final stage in pathMap.stages) {
      if (stage.nodes.any((n) => n.id == nextPathNode?.id)) {
        nextStageLevel = stage.level;
        break;
      }
    }
  } catch (_) {
    pathAvailable = false;
  }

  final dueAsync = ref.watch(srsDueCountProvider);
  final int? dueCount = dueAsync.asData?.value;

  final localFallback = DailyPlanData.fromLocal(
    user: user,
    events: events,
    now: now,
    nextNode: nextPathNode,
    nextNodeStageLevel: nextStageLevel,
    pathAvailable: pathAvailable,
    dueCardsCount: dueCount,
  );

  if (user == null || AppConfig.fakeData) {
    return localFallback;
  }

  try {
    final api = ref.watch(apiClientProvider);
    if ((await api.storage.getToken()) == null) {
      return localFallback;
    }
    final raw = await api.get('/daily-plan');
    if (raw is! Map<String, dynamic>) {
      return localFallback;
    }
    final apiPlan = DailyPlanData.fromApiJson(
      raw,
      fallbackDueCardsCount: dueCount,
      fallbackWeakHanzi: localFallback.weakHanzi,
      fallbackNextNode: localFallback.nextNode,
    );
    // Giữ giá trị nào mới hơn giữa máy (offline chưa sync) và server.
    return DailyPlanData(
      streakDays: apiPlan.streakDays > localFallback.streakDays
          ? apiPlan.streakDays
          : localFallback.streakDays,
      longestStreak: apiPlan.longestStreak > localFallback.longestStreak
          ? apiPlan.longestStreak
          : localFallback.longestStreak,
      xpTotal: apiPlan.xpTotal > localFallback.xpTotal
          ? apiPlan.xpTotal
          : localFallback.xpTotal,
      xpToday: apiPlan.xpToday > localFallback.xpToday
          ? apiPlan.xpToday
          : localFallback.xpToday,
      minutesToday: apiPlan.minutesToday > localFallback.minutesToday
          ? apiPlan.minutesToday
          : localFallback.minutesToday,
      dailyGoalMinutes: apiPlan.dailyGoalMinutes,
      placementDone: apiPlan.placementDone || localFallback.placementDone,
      nextNode: apiPlan.nextNode ?? localFallback.nextNode,
      dueCardsCount: dueCount ?? apiPlan.dueCardsCount,
      weakHanzi: apiPlan.weakHanzi.isNotEmpty
          ? apiPlan.weakHanzi
          : localFallback.weakHanzi,
      pathAvailable: pathAvailable || apiPlan.nextNode != null,
    );
  } catch (_) {
    return localFallback;
  }
});
