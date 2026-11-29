import '../../../core/contracts/models/learning_event.dart';
import '../../../core/contracts/progress_service.dart';

/// Số liệu học tập của một ngày lịch.
class DailyStatPoint {
  final DateTime date;
  final int minutes;
  final int xp;

  const DailyStatPoint({
    required this.date,
    required this.minutes,
    required this.xp,
  });

  factory DailyStatPoint.fromJson(Map<String, dynamic> json) {
    final parsed = DateTime.parse(json['date'] as String);
    return DailyStatPoint(
      date: DateTime(parsed.year, parsed.month, parsed.day),
      minutes: (json['minutes'] as num?)?.toInt() ?? 0,
      xp: (json['xp'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Dữ liệu thống kê tổng hợp dùng chung cho API online và chế độ ngoại tuyến.
class LearningStatistics {
  final List<DailyStatPoint> weeklyMinutes;
  final Map<String, double> toneAccuracy;
  final List<DailyStatPoint> heatmapDays;
  final int masteredHanziCount;
  final int learnedWordsCount;
  final int totalMinutes;
  final int currentStreak;
  final int longestStreak;
  final int xpTotal;

  const LearningStatistics({
    required this.weeklyMinutes,
    required this.toneAccuracy,
    required this.heatmapDays,
    required this.masteredHanziCount,
    required this.learnedWordsCount,
    required this.totalMinutes,
    required this.currentStreak,
    required this.longestStreak,
    required this.xpTotal,
  });

  bool get hasToneData => toneAccuracy.values.any((value) => value > 0);

  bool get hasWeeklyActivity =>
      weeklyMinutes.any((day) => day.minutes > 0 || day.xp > 0);

  bool get hasHeatmapActivity =>
      heatmapDays.any((day) => day.minutes > 0 || day.xp > 0);

  bool get isEmpty =>
      xpTotal == 0 &&
      totalMinutes == 0 &&
      masteredHanziCount == 0 &&
      learnedWordsCount == 0 &&
      !hasToneData &&
      !hasHeatmapActivity;

  factory LearningStatistics.fromJson(Map<String, dynamic> json) {
    final rawTones =
        json['tone_accuracy'] as Map<String, dynamic>? ?? const {};
    return LearningStatistics(
      weeklyMinutes: [
        for (final item in json['weekly_minutes'] as List<dynamic>? ?? const [])
          DailyStatPoint.fromJson(item as Map<String, dynamic>),
      ],
      toneAccuracy: {
        for (final key in StatisticsCalculator.toneKeys)
          key: (rawTones[key] as num?)?.toDouble() ?? 0.0,
      },
      heatmapDays: [
        for (final item in json['heatmap_days'] as List<dynamic>? ?? const [])
          DailyStatPoint.fromJson(item as Map<String, dynamic>),
      ],
      masteredHanziCount:
          (json['mastered_hanzi_count'] as num?)?.toInt() ?? 0,
      learnedWordsCount: (json['learned_words_count'] as num?)?.toInt() ?? 0,
      totalMinutes: (json['total_minutes'] as num?)?.toInt() ?? 0,
      currentStreak: (json['current_streak'] as num?)?.toInt() ?? 0,
      longestStreak: (json['longest_streak'] as num?)?.toInt() ?? 0,
      xpTotal: (json['xp_total'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Tính thống kê ngoại tuyến từ danh sách [LearningEvent], khớp quy tắc server.
class StatisticsCalculator {
  static const List<String> toneKeys = ['1', '2', '3', '4'];
  static const int weeklyDaysCount = 7;
  static const int heatmapDaysCount = 84;
  static const double masteredHanziMinScore = 80.0;
  static const int learnedWordMinQuality = 4;

  const StatisticsCalculator();

  LearningStatistics compute(List<LearningEvent> events, {DateTime? now}) {
    final today = ProgressSummary.dateOnly(now ?? DateTime.now());
    final summary = ProgressSummary.from(events, now: today);

    final masteredHanzi = <String>{};
    final learnedWords = <String>{};
    final toneTotals = <String, double>{for (final k in toneKeys) k: 0.0};
    final toneCounts = <String, int>{for (final k in toneKeys) k: 0};

    for (final event in events) {
      switch (event.type) {
        case LearningEventType.characterWritten:
          final ref = event.refId;
          final score = event.score;
          if (ref != null &&
              ref.isNotEmpty &&
              score != null &&
              score >= masteredHanziMinScore) {
            masteredHanzi.add(ref);
          }
        case LearningEventType.srsReview:
          final ref = event.refId;
          final quality = event.data?['quality'];
          if (ref != null &&
              ref.isNotEmpty &&
              quality is num &&
              quality >= learnedWordMinQuality) {
            learnedWords.add(ref);
          }
        case LearningEventType.pronunciationScored:
          final tones = event.data?['tones'];
          if (tones is Map) {
            for (final key in toneKeys) {
              final value = tones[key];
              if (value is num) {
                toneTotals[key] =
                    toneTotals[key]! + value.toDouble().clamp(0.0, 100.0);
                toneCounts[key] = toneCounts[key]! + 1;
              }
            }
          }
        default:
          break;
      }
    }

    List<DailyStatPoint> buildRange(int days) {
      return List.generate(days, (index) {
        final offset = days - 1 - index;
        final day = DateTime(today.year, today.month, today.day - offset);
        return DailyStatPoint(
          date: day,
          minutes: summary.minutesByDay[day] ?? 0,
          xp: summary.xpByDay[day] ?? 0,
        );
      });
    }

    final toneAccuracy = <String, double>{
      for (final key in toneKeys)
        key: toneCounts[key]! > 0
            ? double.parse(
                (toneTotals[key]! / toneCounts[key]!).toStringAsFixed(1),
              )
            : 0.0,
    };

    final totalMinutes = summary.minutesByDay.values.fold<int>(
      0,
      (sum, minutes) => sum + minutes,
    );

    return LearningStatistics(
      weeklyMinutes: buildRange(weeklyDaysCount),
      toneAccuracy: toneAccuracy,
      heatmapDays: buildRange(heatmapDaysCount),
      masteredHanziCount: masteredHanzi.length,
      learnedWordsCount: learnedWords.length,
      totalMinutes: totalMinutes,
      currentStreak: summary.currentStreak,
      longestStreak: summary.longestStreak,
      xpTotal: summary.xpTotal,
    );
  }
}

const statisticsCalculator = StatisticsCalculator();
