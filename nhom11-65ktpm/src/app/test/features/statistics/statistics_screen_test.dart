import 'dart:convert';
import 'dart:io';

import 'package:chailish/core/constants/app_constants.dart';
import 'package:chailish/core/contracts/contracts.dart';
import 'package:chailish/core/network/api_client.dart';
import 'package:chailish/core/storage/secure_storage_service.dart';
import 'package:chailish/core/theme/app_theme.dart';
import 'package:chailish/features/statistics/domain/statistics_calculator.dart';
import 'package:chailish/features/statistics/presentation/screens/statistics_screen.dart';
import 'package:chailish/features/statistics/presentation/statistics_providers.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('StatisticsCalculator', () {
    test('returns empty stats when there are no events', () {
      final now = DateTime(2026, 11, 30, 14, 0);
      final stats = statisticsCalculator.compute(const [], now: now);

      expect(stats.isEmpty, isTrue);
      expect(stats.weeklyMinutes, hasLength(7));
      expect(stats.heatmapDays, hasLength(84));
      expect(stats.masteredHanziCount, 0);
      expect(stats.learnedWordsCount, 0);
      expect(stats.totalMinutes, 0);
      expect(stats.currentStreak, 0);
      expect(stats.longestStreak, 0);
      expect(stats.xpTotal, 0);
      expect(stats.toneAccuracy, {'1': 0.0, '2': 0.0, '3': 0.0, '4': 0.0});
    });

    test('computes mastered hanzi, learned words, tones, and ranges accurately', () {
      final now = DateTime(2026, 11, 30, 20, 0);
      final events = [
        LearningEvent(
          type: LearningEventType.characterWritten,
          occurredAt: DateTime(2026, 11, 30, 10, 0),
          xp: 2,
          durationSec: 120,
          score: 85,
          refId: '好',
        ),
        LearningEvent(
          type: LearningEventType.characterWritten,
          occurredAt: DateTime(2026, 11, 29, 10, 0),
          xp: 2,
          durationSec: 60,
          score: 92,
          refId: '好',
        ),
        LearningEvent(
          type: LearningEventType.characterWritten,
          occurredAt: DateTime(2026, 11, 29, 11, 0),
          xp: 2,
          durationSec: 60,
          score: 79,
          refId: '人',
        ),
        LearningEvent(
          type: LearningEventType.srsReview,
          occurredAt: DateTime(2026, 11, 30, 11, 0),
          xp: 1,
          durationSec: 60,
          refId: 'hsk1-greetings-01/ni-hao',
          data: const {'quality': 4},
        ),
        LearningEvent(
          type: LearningEventType.srsReview,
          occurredAt: DateTime(2026, 11, 30, 12, 0),
          xp: 1,
          durationSec: 0,
          refId: 'hsk1-greetings-01/ni-hao',
          data: const {'quality': 5},
        ),
        LearningEvent(
          type: LearningEventType.srsReview,
          occurredAt: DateTime(2026, 11, 30, 12, 5),
          xp: 1,
          durationSec: 0,
          refId: 'hsk1-greetings-01/xie-xie',
          data: const {'quality': 3},
        ),
        LearningEvent(
          type: LearningEventType.pronunciationScored,
          occurredAt: DateTime(2026, 11, 30, 13, 0),
          xp: 5,
          durationSec: 60,
          score: 91,
          refId: '你好',
          data: const {
            'tones': {'1': 80, '2': 60, '3': 90},
          },
        ),
        LearningEvent(
          type: LearningEventType.pronunciationScored,
          occurredAt: DateTime(2026, 11, 29, 13, 0),
          xp: 2,
          durationSec: 60,
          score: 82,
          refId: '谢谢',
          data: const {
            'tones': {'1': 90, '2': 80},
          },
        ),
        // Old event outside 84-day heatmap, still counts in totalMinutes & masteredHanzi
        LearningEvent(
          type: LearningEventType.characterWritten,
          occurredAt: DateTime(2026, 8, 1, 10, 0),
          xp: 2,
          durationSec: 180,
          score: 88,
          refId: '学',
        ),
      ];

      final stats = statisticsCalculator.compute(events, now: now);

      expect(stats.isEmpty, isFalse);
      expect(stats.masteredHanziCount, 2); // 好, 学
      expect(stats.learnedWordsCount, 1); // ni-hao
      expect(stats.totalMinutes, 10); // (240 + 180 + 180) ~/ 60 = 4 + 3 + 3
      expect(stats.weeklyMinutes.last.minutes, 4);
      expect(stats.weeklyMinutes[stats.weeklyMinutes.length - 2].minutes, 3);
      expect(stats.heatmapDays, hasLength(84));
      expect(stats.toneAccuracy, {'1': 85.0, '2': 70.0, '3': 90.0, '4': 0.0});
      expect(stats.currentStreak, 2);
      expect(stats.longestStreak, 2);
      expect(stats.xpTotal, 18);
    });

    test('computes demo statistics from generateDemoEvents()', () async {
      final lessons = await AssetLessonRepository().lessons();
      final demoEvents = generateDemoEvents(
        lessons,
        days: 30,
        now: DateTime(2026, 11, 30, 12, 0),
      );

      final stats = statisticsCalculator.compute(
        demoEvents,
        now: DateTime(2026, 11, 30, 12, 0),
      );

      expect(stats.isEmpty, isFalse);
      expect(stats.weeklyMinutes, hasLength(7));
      expect(stats.heatmapDays, hasLength(84));
      expect(stats.totalMinutes, greaterThan(0));
      expect(stats.xpTotal, greaterThan(0));
      expect(stats.currentStreak, greaterThanOrEqualTo(5));
      expect(stats.learnedWordsCount, greaterThan(0));
      expect(stats.hasToneData, isTrue);
      for (final key in StatisticsCalculator.toneKeys) {
        expect(stats.toneAccuracy[key], inInclusiveRange(0.0, 100.0));
      }
    });
  });

  group('statisticsProvider', () {
    test('uses API /me/statistics when authenticated and online', () async {
      FlutterSecureStorage.setMockInitialValues({
        AppConstants.tokenKey: 'access-token',
      });
      final requestedPaths = <String>[];
      final api = ApiClient(
        baseUrl: 'http://example.test/api',
        storage: SecureStorageService(const FlutterSecureStorage()),
        client: MockClient((request) async {
          requestedPaths.add(request.url.path);
          return http.Response(
            jsonEncode({
              'weekly_minutes': [
                for (var i = 6; i >= 0; i--)
                  {
                    'date': DateTime(2026, 11, 30 - i)
                        .toIso8601String()
                        .split('T')
                        .first,
                    'minutes': i == 0 ? 25 : 10,
                    'xp': 15,
                  },
              ],
              'tone_accuracy': {'1': 91.5, '2': 82.0, '3': 76.5, '4': 88.0},
              'heatmap_days': [
                for (var i = 83; i >= 0; i--)
                  {
                    'date': DateTime(2026, 11, 30 - i)
                        .toIso8601String()
                        .split('T')
                        .first,
                    'minutes': i < 3 ? 12 : 0,
                    'xp': i < 3 ? 10 : 0,
                  },
              ],
              'mastered_hanzi_count': 14,
              'learned_words_count': 32,
              'total_minutes': 185,
              'current_streak': 4,
              'longest_streak': 9,
              'xp_total': 420,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      final container = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(api),
          currentUserProvider.overrideWith(
            (ref) async => const UserProfile(
              id: 'u-1',
              email: 'demo@chailish.dev',
              fullName: 'Demo',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final stats = await container.read(statisticsProvider.future);
      expect(requestedPaths, contains('/api/me/statistics'));
      expect(stats.masteredHanziCount, 14);
      expect(stats.learnedWordsCount, 32);
      expect(stats.totalMinutes, 185);
      expect(stats.currentStreak, 4);
      expect(stats.longestStreak, 9);
      expect(stats.xpTotal, 420);
      expect(stats.toneAccuracy['1'], 91.5);
    });

    test('falls back to local calculator when offline while authenticated', () async {
      final api = ApiClient(
        baseUrl: 'http://example.test/api',
        storage: SecureStorageService(const FlutterSecureStorage()),
        client: MockClient((_) async => throw const SocketException('offline')),
      );
      final localEvent = LearningEvent(
        type: LearningEventType.characterWritten,
        occurredAt: DateTime.now(),
        xp: 2,
        durationSec: 180,
        score: 90,
        refId: '好',
      );

      final container = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(api),
          currentUserProvider.overrideWith(
            (ref) async => const UserProfile(
              id: 'u-1',
              email: 'demo@chailish.dev',
              fullName: 'Demo',
            ),
          ),
          learningEventsProvider.overrideWith(
            (ref) => Stream.value([localEvent]),
          ),
        ],
      );
      addTearDown(container.dispose);

      final stats = await container.read(statisticsProvider.future);
      expect(stats.masteredHanziCount, 1);
      expect(stats.totalMinutes, 3);
      expect(stats.xpTotal, 2);
    });
  });

  group('StatisticsScreen widget', () {
    Widget wrapScreen({
      required List<LearningEvent> events,
      ThemeData? theme,
    }) {
      return ProviderScope(
        overrides: [
          currentUserProvider.overrideWith((ref) async => null),
          learningEventsProvider.overrideWith((ref) => Stream.value(events)),
        ],
        child: MaterialApp(
          theme: theme ?? AppTheme.lightTheme,
          home: const StatisticsScreen(),
        ),
      );
    }

    testWidgets('shows graceful empty state when user has no learning events', (
      tester,
    ) async {
      await tester.pumpWidget(wrapScreen(events: const []));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('statistics-empty-state')), findsOneWidget);
      expect(find.text('Chưa Có Dữ Liệu Học Tập'), findsOneWidget);
      expect(find.byType(BarChart), findsNothing);
      expect(find.byType(RadarChart), findsNothing);
    });

    testWidgets(
      'renders summary cards, BarChart, RadarChart, and 12x7 heatmap with generateDemoEvents()',
      (tester) async {
        final lessons = await tester.runAsync(
          () => AssetLessonRepository().lessons(),
        );
        final demoEvents = generateDemoEvents(lessons!, days: 30);

        await tester.pumpWidget(wrapScreen(events: demoEvents));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));

        expect(find.text('Thống Kê Tiến Độ'), findsOneWidget);
        expect(find.byKey(const Key('stat-card-hanzi')), findsOneWidget);
        expect(find.byKey(const Key('stat-card-words')), findsOneWidget);
        expect(find.byKey(const Key('stat-card-minutes')), findsOneWidget);
        expect(find.text('Hán tự thuộc'), findsOneWidget);
        expect(find.text('Từ đã học'), findsOneWidget);
        expect(find.text('Tổng phút học'), findsOneWidget);

        expect(find.text('Thời Gian Học 7 Ngày Qua'), findsOneWidget);
        expect(find.byType(BarChart), findsOneWidget);

        await tester.drag(find.byType(ListView), const Offset(0, -350));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Độ Chính Xác Thanh Điệu'), findsOneWidget);
        expect(find.byType(RadarChart), findsOneWidget);

        await tester.drag(find.byType(ListView), const Offset(0, -450));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Hoạt Động 12 Tuần Qua'), findsOneWidget);
        expect(find.byKey(const Key('heatmap-cell-0')), findsOneWidget);
        expect(find.byKey(const Key('heatmap-cell-83')), findsOneWidget);

        await tester.tap(find.byKey(const Key('heatmap-cell-83')));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Chạm vào ô để xem chi tiết ngày'), findsNothing);
      },
    );

    testWidgets('renders cleanly in dark mode', (tester) async {
      final lessons = await tester.runAsync(
        () => AssetLessonRepository().lessons(),
      );
      final demoEvents = generateDemoEvents(lessons!, days: 14);

      await tester.pumpWidget(
        wrapScreen(events: demoEvents, theme: AppTheme.darkTheme),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      expect(find.byKey(const Key('stat-card-hanzi')), findsOneWidget);
      expect(find.byType(BarChart), findsOneWidget);
    });
  });
}
