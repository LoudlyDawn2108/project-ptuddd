import 'dart:convert';

import 'package:chailish/core/constants/app_constants.dart';
import 'package:chailish/core/contracts/contracts.dart';
import 'package:chailish/core/network/api_client.dart';
import 'package:chailish/core/storage/secure_storage_service.dart';
import 'package:chailish/core/theme/app_theme.dart';
import 'package:chailish/features/home/domain/daily_plan.dart';
import 'package:chailish/features/home/presentation/daily_plan_providers.dart';
import 'package:chailish/features/home/presentation/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _FakePathRepo implements PathRepository {
  final PathMap? map;
  final bool shouldThrow;

  _FakePathRepo({this.map, this.shouldThrow = false});

  @override
  Future<PathMap> loadPath() async {
    if (shouldThrow) {
      throw StateError('path service unavailable');
    }
    return map!;
  }
}

http.Response _jsonResponse(Object body, [int statusCode = 200]) {
  return http.Response(
    jsonEncode(body),
    statusCode,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('DailyPlan domain logic', () {
    test('timeOfDayGreeting trả đúng lời chào sáng / chiều / tối', () {
      expect(timeOfDayGreeting(DateTime(2026, 11, 30, 8, 30)), 'Chào buổi sáng');
      expect(timeOfDayGreeting(DateTime(2026, 11, 30, 14, 0)), 'Chào buổi chiều');
      expect(timeOfDayGreeting(DateTime(2026, 11, 30, 20, 15)), 'Chào buổi tối');
    });

    test('extractWeakHanzi lọc chữ có lần viết gần nhất < 70 và bỏ chữ đã cải thiện', () {
      final t0 = DateTime(2026, 11, 30, 10, 0);
      final events = [
        LearningEvent(
          id: 'w1',
          type: LearningEventType.characterWritten,
          occurredAt: t0,
          refId: '你',
          score: 50,
          xp: 2,
        ),
        LearningEvent(
          id: 'w2',
          type: LearningEventType.characterWritten,
          occurredAt: t0.add(const Duration(minutes: 5)),
          refId: '你',
          score: 90, // đã viết lại đạt >= 70
          xp: 2,
        ),
        LearningEvent(
          id: 'w3',
          type: LearningEventType.characterWritten,
          occurredAt: t0.add(const Duration(minutes: 6)),
          refId: '口',
          score: 64,
          xp: 2,
        ),
        LearningEvent(
          id: 'w4',
          type: LearningEventType.characterWritten,
          occurredAt: t0.add(const Duration(minutes: 10)),
          refId: '好',
          score: 48,
          xp: 2,
        ),
      ];

      expect(extractWeakHanzi(events), ['好', '口']);
    });

    test('DailyPlanNextNode.fromApiJson đọc stage_level của chặng', () {
      final node = DailyPlanNextNode.fromApiJson({
        'id': 9,
        'title': 'Kiểm tra chặng HSK 2',
        'node_type': 'stage_test',
        'lesson_id': null,
        'xp_reward': 50,
        'stage_level': 'HSK2',
      });
      expect(node.stageLevel, 'HSK2');
      expect(node.lessonId, isNull);
    });
  });

  group('HomeScreen Dashboard UI', () {
    testWidgets('hiển thị lời chào theo giờ, streak/XP/mục tiêu, banner đầu vào và Kế hoạch hôm nay từ dữ liệu cục bộ', (
      tester,
    ) async {
      final now = DateTime(2026, 11, 30, 9, 0);
      final events = [
        LearningEvent(
          id: 'ev-today-1',
          type: LearningEventType.srsReview,
          occurredAt: now.subtract(const Duration(minutes: 20)),
          durationSec: 360, // 6 phút
          xp: 15,
        ),
        LearningEvent(
          id: 'ev-today-2',
          type: LearningEventType.characterWritten,
          occurredAt: now.subtract(const Duration(minutes: 10)),
          durationSec: 240, // +4 phút = 10 phút
          refId: '好',
          score: 55,
          xp: 2,
        ),
        LearningEvent(
          id: 'ev-yesterday',
          type: LearningEventType.lessonCompleted,
          occurredAt: now.subtract(const Duration(days: 1)),
          durationSec: 300,
          refId: 'hsk1-greetings-01',
          score: 90,
          xp: 20,
        ),
      ];

      const pathMap = PathMap(
        stages: [
          PathStage(
            id: 1,
            title: 'HSK 1',
            order: 1,
            level: 'HSK1',
            nodes: [
              PathNode(
                id: 101,
                title: 'Bài 2: Số đếm',
                order: 2,
                lessonId: 2,
                status: NodeStatus.available,
              ),
            ],
          ),
        ],
        nextNodeId: 101,
        totalNodes: 1,
        completedNodes: 0,
      );

      final navigated = <String>[];
      final router = GoRouter(
        initialLocation: AppConstants.homeRoute,
        routes: [
          GoRoute(
            path: AppConstants.homeRoute,
            builder: (_, _) => const HomeScreen(),
          ),
          GoRoute(
            path: AppConstants.writingRoute,
            builder: (_, state) {
              navigated.add(state.uri.toString());
              return Scaffold(body: Text('WRITING:${state.uri.queryParameters['hanzi']}'));
            },
          ),
          GoRoute(
            path: AppConstants.badgesRoute,
            builder: (_, _) => const Scaffold(body: Text('BADGES_PAGE')),
          ),
          GoRoute(
            path: AppConstants.leaderboardRoute,
            builder: (_, _) => const Scaffold(body: Text('LEADERBOARD_PAGE')),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeClockProvider.overrideWithValue(() => now),
            currentUserProvider.overrideWith((ref) async => null),
            learningEventsProvider.overrideWith((ref) => Stream.value(events)),
            pathRepositoryProvider.overrideWithValue(_FakePathRepo(map: pathMap)),
            srsDueCountProvider.overrideWith((ref) => Stream.value(7)),
          ],
          child: MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Chào buổi sáng, Học viên!'), findsOneWidget);
      expect(find.text('Mục tiêu: 15 phút học mỗi ngày'), findsOneWidget);
      expect(find.text('2 ngày liên tiếp'), findsOneWidget);
      expect(find.text('37 XP'), findsOneWidget);
      expect(find.text('10′'), findsOneWidget);

      expect(find.byKey(const Key('home-placement-banner')), findsOneWidget);
      expect(find.text('Kế Hoạch Học Hôm Nay'), findsOneWidget);
      expect(find.text('Bài 2: Số đếm'), findsOneWidget);
      expect(find.text('7 thẻ từ vựng cần ôn hôm nay'), findsOneWidget);
      expect(find.byKey(const Key('weak-hanzi-好')), findsOneWidget);

      await Scrollable.ensureVisible(
        tester.element(find.byKey(const Key('weak-hanzi-好'))),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('weak-hanzi-好')));
      await tester.pumpAndSettle();

      expect(navigated, ['/writing?hanzi=%E5%A5%BD']);
      expect(find.text('WRITING:好'), findsOneWidget);
    });

    testWidgets('bài kiểm tra chặng HSK2 mở stage-quiz với level=HSK2, không cố định HSK1', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      const pathMap = PathMap(
        stages: [
          PathStage(
            id: 2,
            title: 'HSK 2',
            order: 2,
            level: 'HSK2',
            nodes: [
              PathNode(id: 205, title: 'Kiểm tra chặng HSK 2', order: 5, status: NodeStatus.available),
            ],
          ),
        ],
        nextNodeId: 205,
        totalNodes: 1,
        completedNodes: 0,
      );
      final navigated = <String>[];
      final router = GoRouter(
        initialLocation: AppConstants.homeRoute,
        routes: [
          GoRoute(path: AppConstants.homeRoute, builder: (_, _) => const HomeScreen()),
          GoRoute(
            path: AppConstants.stageQuizRoute,
            builder: (_, state) {
              navigated.add(state.uri.toString());
              return const Scaffold(body: Text('STAGE_QUIZ'));
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeClockProvider.overrideWithValue(() => DateTime(2026, 11, 30, 9)),
            currentUserProvider.overrideWith((ref) async => null),
            learningEventsProvider.overrideWith((ref) => Stream.value(const <LearningEvent>[])),
            pathRepositoryProvider.overrideWithValue(_FakePathRepo(map: pathMap)),
            srsDueCountProvider.overrideWith((ref) => Stream.value(0)),
          ],
          child: MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Kiểm tra chặng HSK 2'));
      await tester.pumpAndSettle();

      expect(navigated, hasLength(1));
      expect(Uri.parse(navigated.single).queryParameters['level'], 'HSK2');
      expect(find.text('STAGE_QUIZ'), findsOneWidget);
    });

    testWidgets('khi đã đăng nhập gọi GET /daily-plan và ẩn banner đầu vào nếu placement_done = true', (
      tester,
    ) async {
      final storage = SecureStorageService(const FlutterSecureStorage());
      await storage.saveToken('token-dashboard');
      var calledDailyPlan = false;

      final api = ApiClient(
        baseUrl: 'http://localhost:8000/api',
        storage: storage,
        client: MockClient((request) async {
          if (request.url.path.endsWith('/daily-plan')) {
            calledDailyPlan = true;
            return _jsonResponse({
              'current_streak': 5,
              'longest_streak': 8,
              'xp_total': 240,
              'xp_today': 35,
              'minutes_today': 18,
              'daily_goal_minutes': 20,
              'due_cards_count': 4,
              'placement_done': true,
              'next_node': {
                'id': 3,
                'title': 'Bài 3: Gia đình',
                'node_type': 'lesson',
                'lesson_id': 3,
                'xp_reward': 20,
              },
              'weak_hanzi': ['大', '口'],
            });
          }
          return _jsonResponse({});
        }),
      );

      const user = UserProfile(
        id: 'u1',
        email: 'bao@chailish.dev',
        fullName: 'Ngọc Bảo',
        displayName: 'Bảo',
        avatarUrl: 'preset:tea',
        level: 'HSK1',
        dailyGoalMinutes: 20,
        xpTotal: 240,
        placementDone: true,
      );

      final router = GoRouter(
        initialLocation: AppConstants.homeRoute,
        routes: [
          GoRoute(path: AppConstants.homeRoute, builder: (_, _) => const HomeScreen()),
          GoRoute(path: AppConstants.badgesRoute, builder: (_, _) => const Scaffold(body: Text('BADGES_VIEW'))),
          GoRoute(path: AppConstants.leaderboardRoute, builder: (_, _) => const Scaffold(body: Text('LB_VIEW'))),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeClockProvider.overrideWithValue(() => DateTime(2026, 11, 30, 19, 30)),
            secureStorageProvider.overrideWithValue(storage),
            apiClientProvider.overrideWithValue(api),
            currentUserProvider.overrideWith((ref) async => user),
            learningEventsProvider.overrideWith((ref) => Stream.value(const [])),
            srsDueCountProvider.overrideWith((ref) => Stream.value(4)),
            pathRepositoryProvider.overrideWithValue(
              _FakePathRepo(
                map: const PathMap(stages: [], nextNodeId: null, totalNodes: 0, completedNodes: 0),
              ),
            ),
          ],
          child: MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(calledDailyPlan, isTrue);
      expect(find.text('Chào buổi tối, Bảo!'), findsOneWidget);
      expect(find.text('Mục tiêu: 20 phút học mỗi ngày'), findsOneWidget);
      expect(find.text('5 ngày liên tiếp'), findsOneWidget);
      expect(find.text('240 XP'), findsOneWidget);
      expect(find.text('18′'), findsOneWidget);
      expect(find.text('Bài 3: Gia đình'), findsOneWidget);
      expect(find.byKey(const Key('home-placement-banner')), findsNothing);
      expect(find.byKey(const Key('weak-hanzi-大')), findsOneWidget);
      expect(find.byKey(const Key('weak-hanzi-口')), findsOneWidget);

      await Scrollable.ensureVisible(
        tester.element(find.byKey(const Key('home-leaderboard-card'))),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home-leaderboard-card')));
      await tester.pumpAndSettle();
      expect(find.text('LB_VIEW'), findsOneWidget);
    });

    testWidgets('nguồn dữ liệu lỗi (path / SRS) chỉ ẩn phần đó, không làm hỏng Trang chủ', (
      tester,
    ) async {
      final router = GoRouter(
        initialLocation: AppConstants.homeRoute,
        routes: [
          GoRoute(path: AppConstants.homeRoute, builder: (_, _) => const HomeScreen()),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProvider.overrideWith((ref) async => null),
            learningEventsProvider.overrideWith((ref) => Stream.value(const [])),
            pathRepositoryProvider.overrideWithValue(_FakePathRepo(shouldThrow: true)),
            srsDueCountProvider.overrideWith((ref) => Stream<int>.error(StateError('db error'))),
          ],
          child: MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Kế Hoạch Học Hôm Nay'), findsOneWidget);
      expect(find.byKey(const Key('daily-plan-next-lesson')), findsNothing);
      expect(find.byKey(const Key('daily-plan-srs')), findsNothing);
      expect(find.byKey(const Key('daily-plan-weak-hanzi')), findsOneWidget);
      expect(find.text('Tính Năng Cốt Lõi'), findsOneWidget);
    });
  });
}
