import 'dart:convert';
import 'dart:io';

import 'package:chailish/core/constants/app_constants.dart';
import 'package:chailish/core/contracts/auth_repository.dart';
import 'package:chailish/core/contracts/models/user_profile.dart';
import 'package:chailish/core/network/api_client.dart';
import 'package:chailish/core/storage/secure_storage_service.dart';
import 'package:chailish/core/theme/app_theme.dart';
import 'package:chailish/features/leaderboard/presentation/screens/leaderboard_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _jsonResponse(Object data, [int status = 200]) => http.Response(
  jsonEncode(data),
  status,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

Map<String, dynamic> _leaderboardPayload({
  String period = 'week',
  int? myRank,
  int? myXp,
  bool empty = false,
}) {
  if (empty) {
    return {
      'period': period,
      'top': const [],
      'my_rank': myRank,
      'my_xp': myXp,
    };
  }
  return {
    'period': period,
    'my_rank': myRank,
    'my_xp': myXp,
    'top': [
      {
        'user_id': 'u-1',
        'display_name': 'Minh Anh',
        'avatar_url': 'preset:dragon',
        'level': 'HSK2',
        'xp': period == 'all' ? 1200 : 540,
        'rank': 1,
      },
      {
        'user_id': 'u-2',
        'display_name': 'Hoàng Nam',
        'avatar_url': 'preset:panda',
        'level': 'HSK2',
        'xp': period == 'all' ? 980 : 465,
        'rank': 2,
      },
      {
        'user_id': 'u-3',
        'display_name': 'Thảo Vy',
        'avatar_url': 'preset:lotus',
        'level': 'HSK1',
        'xp': period == 'all' ? 750 : 390,
        'rank': 3,
      },
      {
        'user_id': 'u-me',
        'display_name': 'Tiểu Đệ',
        'avatar_url': 'preset:tea',
        'level': 'HSK1',
        'xp': period == 'all' ? 500 : 210,
        'rank': 4,
      },
    ],
  };
}

Widget _wrapLeaderboard({
  required ApiClient api,
  required SecureStorageService storage,
  UserProfile? user,
}) {
  final router = GoRouter(
    initialLocation: AppConstants.leaderboardRoute,
    routes: [
      GoRoute(
        path: AppConstants.leaderboardRoute,
        builder: (_, _) => const LeaderboardScreen(),
      ),
      GoRoute(
        path: AppConstants.loginRoute,
        builder: (_, _) => const Scaffold(body: Text('LOGIN_ROUTE')),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      secureStorageProvider.overrideWithValue(storage),
      apiClientProvider.overrideWithValue(api),
      currentUserProvider.overrideWith((ref) async => user),
    ],
    child: MaterialApp.router(
      theme: AppTheme.lightTheme,
      routerConfig: router,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('LeaderboardScreen', () {
    testWidgets('renders top learners, my_rank card and switches periods when logged in', (
      tester,
    ) async {
      final storage = SecureStorageService(const FlutterSecureStorage());
      final requestedPeriods = <String>[];

      final api = ApiClient(
        baseUrl: 'http://localhost:8000/api',
        storage: storage,
        client: MockClient((request) async {
          final period = request.url.queryParameters['period'] ?? 'week';
          requestedPeriods.add(period);
          return _jsonResponse(
            _leaderboardPayload(
              period: period,
              myRank: 4,
              myXp: period == 'all' ? 500 : 210,
            ),
          );
        }),
      );

      const me = UserProfile(
        id: 'u-me',
        email: 'de@chailish.dev',
        fullName: 'Nguyễn Văn Đệ',
        displayName: 'Tiểu Đệ',
        avatarUrl: 'preset:tea',
        level: 'HSK1',
        xpTotal: 500,
      );

      await tester.pumpWidget(
        _wrapLeaderboard(api: api, storage: storage, user: me),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('leaderboard-my-rank-card')), findsOneWidget);
      expect(find.text('#4'), findsWidgets);
      expect(find.text('Tiểu Đệ (Bạn)'), findsWidgets);
      expect(find.text('210 XP'), findsWidgets);
      expect(find.byKey(const Key('leaderboard-top3')), findsOneWidget);
      expect(find.text('Minh Anh'), findsOneWidget);
      expect(find.text('Hoàng Nam'), findsOneWidget);
      expect(find.text('Thảo Vy'), findsOneWidget);
      expect(requestedPeriods, ['week']);

      await tester.tap(find.byKey(const Key('leaderboard-period-all')));
      await tester.pumpAndSettle();

      expect(requestedPeriods, ['week', 'all']);
      expect(find.text('1200 XP'), findsOneWidget);
      expect(find.text('500 XP'), findsWidgets);
    });

    testWidgets('shows public top learners and guest login banner when logged out', (
      tester,
    ) async {
      final storage = SecureStorageService(const FlutterSecureStorage());
      final api = ApiClient(
        baseUrl: 'http://localhost:8000/api',
        storage: storage,
        client: MockClient((_) async => _jsonResponse(_leaderboardPayload())),
      );

      await tester.pumpWidget(
        _wrapLeaderboard(api: api, storage: storage, user: null),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('leaderboard-guest-banner')), findsOneWidget);
      expect(find.text('Bạn Chưa Đăng Nhập'), findsOneWidget);
      expect(find.text('Minh Anh'), findsOneWidget);

      await tester.tap(find.byKey(const Key('leaderboard-login-btn')));
      await tester.pumpAndSettle();
      expect(find.text('LOGIN_ROUTE'), findsOneWidget);
    });

    testWidgets('shows friendly empty state when leaderboard is empty', (tester) async {
      final storage = SecureStorageService(const FlutterSecureStorage());
      final api = ApiClient(
        baseUrl: 'http://localhost:8000/api',
        storage: storage,
        client: MockClient(
          (_) async => _jsonResponse(_leaderboardPayload(empty: true)),
        ),
      );

      await tester.pumpWidget(
        _wrapLeaderboard(api: api, storage: storage, user: null),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('leaderboard-empty-state')), findsOneWidget);
      expect(find.text('Chưa Có Dữ Liệu Xếp Hạng'), findsOneWidget);
    });

    testWidgets('shows friendly offline fallback when network is unavailable', (
      tester,
    ) async {
      final storage = SecureStorageService(const FlutterSecureStorage());
      final api = ApiClient(
        baseUrl: 'http://localhost:8000/api',
        storage: storage,
        client: MockClient((_) async => throw const SocketException('No internet')),
      );

      await tester.pumpWidget(
        _wrapLeaderboard(api: api, storage: storage, user: null),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('leaderboard-offline-state')), findsOneWidget);
      expect(find.text('Chưa Kết Nối Máy Chủ'), findsOneWidget);
    });
  });
}
