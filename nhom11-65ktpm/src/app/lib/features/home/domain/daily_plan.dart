import '../../../core/contracts/models/learning_event.dart';
import '../../../core/contracts/models/path.dart';
import '../../../core/contracts/models/user_profile.dart';
import '../../../core/contracts/progress_service.dart';

/// Lời chào theo khung giờ trong ngày.
String timeOfDayGreeting(DateTime now) {
  final hour = now.toLocal().hour;
  if (hour < 12) return 'Chào buổi sáng';
  if (hour < 18) return 'Chào buổi chiều';
  return 'Chào buổi tối';
}

/// Rút trích danh sách chữ Hán yếu (lần viết gần nhất có điểm < [threshold]).
List<String> extractWeakHanzi(
  Iterable<LearningEvent> events, {
  double threshold = 70.0,
  int limit = 6,
}) {
  final sorted = events
      .where(
        (e) =>
            e.type == LearningEventType.characterWritten &&
            (e.refId?.trim().isNotEmpty ?? false) &&
            e.score != null,
      )
      .toList()
    ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));

  final seen = <String>{};
  final weak = <String>[];
  for (final event in sorted) {
    final hanzi = event.refId!.trim();
    if (!seen.add(hanzi)) continue;
    if (event.score! < threshold) {
      weak.add(hanzi);
      if (weak.length >= limit) break;
    }
  }
  return weak;
}

class DailyPlanNextNode {
  final int id;
  final String title;
  final String nodeType;
  final int? lessonId;
  final int xpReward;

  /// Trình độ của chặng chứa node (HSK1/HSK2). Bài kiểm tra chặng cần biết để lấy đúng đề.
  final String? stageLevel;

  const DailyPlanNextNode({
    required this.id,
    required this.title,
    this.nodeType = 'lesson',
    this.lessonId,
    this.xpReward = 20,
    this.stageLevel,
  });

  factory DailyPlanNextNode.fromPathNode(PathNode node, {String? stageLevel}) {
    return DailyPlanNextNode(
      id: node.id,
      title: node.title,
      nodeType: node.lessonId == null ? 'stage_test' : 'lesson',
      lessonId: node.lessonId,
      xpReward: node.xpReward,
      stageLevel: stageLevel,
    );
  }

  factory DailyPlanNextNode.fromApiJson(Map<String, dynamic> json) {
    return DailyPlanNextNode(
      id: (json['id'] as num).toInt(),
      title: json['title'] as String,
      nodeType: json['node_type'] as String? ?? 'lesson',
      lessonId: (json['lesson_id'] as num?)?.toInt(),
      xpReward: (json['xp_reward'] as num?)?.toInt() ?? 20,
      stageLevel: json['stage_level'] as String?,
    );
  }
}

class DailyPlanData {
  final int streakDays;
  final int longestStreak;
  final int xpTotal;
  final int xpToday;
  final int minutesToday;
  final int dailyGoalMinutes;
  final bool placementDone;
  final DailyPlanNextNode? nextNode;
  final int? dueCardsCount;
  final List<String> weakHanzi;
  final bool pathAvailable;

  const DailyPlanData({
    required this.streakDays,
    this.longestStreak = 0,
    required this.xpTotal,
    this.xpToday = 0,
    required this.minutesToday,
    required this.dailyGoalMinutes,
    required this.placementDone,
    this.nextNode,
    this.dueCardsCount,
    this.weakHanzi = const [],
    this.pathAvailable = true,
  });

  double get goalProgress {
    final goal = dailyGoalMinutes < 1 ? 1 : dailyGoalMinutes;
    return (minutesToday / goal).clamp(0.0, 1.0);
  }

  factory DailyPlanData.fromLocal({
    required UserProfile? user,
    required List<LearningEvent> events,
    required DateTime now,
    PathNode? nextNode,
    String? nextNodeStageLevel,
    bool pathAvailable = true,
    int? dueCardsCount,
  }) {
    final summary = ProgressSummary.from(events, now: now);
    final today = ProgressSummary.dateOnly(now);
    final goal = (user?.dailyGoalMinutes ?? 15).clamp(1, 300);
    final hasLocalPlacement = events.any(
      (e) => e.type == LearningEventType.placementCompleted,
    );
    final localXp = summary.xpTotal;
    final userXp = user?.xpTotal ?? 0;

    return DailyPlanData(
      streakDays: summary.currentStreak,
      longestStreak: summary.longestStreak,
      xpTotal: localXp > userXp ? localXp : userXp,
      xpToday: summary.xpByDay[today] ?? 0,
      minutesToday: summary.minutesOn(now),
      dailyGoalMinutes: goal,
      placementDone: (user?.placementDone ?? false) || hasLocalPlacement,
      nextNode: nextNode == null
          ? null
          : DailyPlanNextNode.fromPathNode(nextNode, stageLevel: nextNodeStageLevel),
      dueCardsCount: dueCardsCount,
      weakHanzi: extractWeakHanzi(events),
      pathAvailable: pathAvailable,
    );
  }

  factory DailyPlanData.fromApiJson(
    Map<String, dynamic> json, {
    int? fallbackDueCardsCount,
    List<String> fallbackWeakHanzi = const [],
    DailyPlanNextNode? fallbackNextNode,
  }) {
    if (!json.containsKey('current_streak') ||
        !json.containsKey('daily_goal_minutes')) {
      throw const FormatException('Thiếu trường bắt buộc trong /daily-plan');
    }
    final nextRaw = json['next_node'];
    final apiWeak = (json['weak_hanzi'] as List?)
        ?.map((e) => e.toString())
        .where((s) => s.isNotEmpty)
        .toList();

    return DailyPlanData(
      streakDays: (json['current_streak'] as num).toInt(),
      longestStreak: (json['longest_streak'] as num?)?.toInt() ?? 0,
      xpTotal: (json['xp_total'] as num?)?.toInt() ?? 0,
      xpToday: (json['xp_today'] as num?)?.toInt() ?? 0,
      minutesToday: (json['minutes_today'] as num?)?.toInt() ?? 0,
      dailyGoalMinutes: ((json['daily_goal_minutes'] as num).toInt()).clamp(1, 300),
      placementDone: json['placement_done'] as bool? ?? false,
      nextNode: nextRaw is Map
          ? DailyPlanNextNode.fromApiJson(Map<String, dynamic>.from(nextRaw))
          : fallbackNextNode,
      dueCardsCount:
          (json['due_cards_count'] as num?)?.toInt() ?? fallbackDueCardsCount,
      weakHanzi: apiWeak ?? fallbackWeakHanzi,
      pathAvailable: true,
    );
  }
}
