import 'dart:convert';

import 'package:chailish/core/constants/app_constants.dart';
import 'package:chailish/core/contracts/contracts.dart';
import 'package:chailish/core/network/api_client.dart';
import 'package:chailish/core/routing/app_router.dart';
import 'package:chailish/core/storage/database_helper.dart';
import 'package:chailish/core/storage/local_user_repository.dart';
import 'package:chailish/core/storage/secure_storage_service.dart';
import 'package:chailish/core/theme/app_theme.dart';
import 'package:chailish/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:chailish/features/auth/presentation/screens/login_screen.dart';
import 'package:chailish/features/auth/presentation/screens/profile_screen.dart';
import 'package:chailish/features/auth/presentation/screens/register_screen.dart';
import 'package:chailish/features/auth/presentation/screens/settings_screen.dart';
import 'package:flutter/cupertino.dart';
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

Map<String, dynamic> _sampleUserJson({
  String id = 'user-1',
  String email = 'hoc@chailish.vn',
  String fullName = 'Nguyễn Văn Học',
  String? displayName = 'Tiểu Học',
  String? avatarUrl = 'preset:panda',
  String level = 'HSK1',
  int dailyGoalMinutes = 20,
  String? reminderTime = '20:30',
  int xpTotal = 120,
}) => {
  'id': id,
  'email': email,
  'full_name': fullName,
  'display_name': displayName,
  'avatar_url': avatarUrl,
  'level': level,
  'daily_goal_minutes': dailyGoalMinutes,
  'reminder_time': reminderTime,
  'xp_total': xpTotal,
  'placement_done': true,
};

Widget _wrapRouter(
  GoRouter router,
  ApiClient api,
  SecureStorageService storage,
) {
  return ProviderScope(
    overrides: [
      secureStorageProvider.overrideWithValue(storage),
      apiClientProvider.overrideWithValue(api),
    ],
    child: MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('Auth & Profile Contracts', () {
    test('UserProfile.fromJson parses reminder_time', () {
      final profile = UserProfile.fromJson(
        _sampleUserJson(reminderTime: '07:45'),
      );
      expect(profile.reminderTime, '07:45');

      final noReminder = UserProfile.fromJson(
        _sampleUserJson(reminderTime: null),
      );
      expect(noReminder.reminderTime, isNull);
    });

    test(
      'ApiClient.patch sends PATCH with Bearer token and refreshes on 401',
      () async {
        final storage = SecureStorageService(const FlutterSecureStorage());
        await storage.saveToken('expired-token');
        await storage.saveRefreshToken('valid-refresh');

        final api = ApiClient(
          baseUrl: 'http://localhost:8000/api',
          storage: storage,
          client: MockClient((request) async {
            if (request.url.path.endsWith('/auth/refresh')) {
              return _jsonResponse({
                'access_token': 'fresh-token',
                'refresh_token': 'fresh-refresh',
              });
            }
            if (request.method == 'PATCH' && request.url.path.endsWith('/me')) {
              if (request.headers['Authorization'] != 'Bearer fresh-token') {
                return _jsonResponse({'detail': 'Expired'}, 401);
              }
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              return _jsonResponse(
                _sampleUserJson(fullName: body['full_name'] as String),
              );
            }
            return _jsonResponse({'detail': 'Not found'}, 404);
          }),
        );

        final result = await api.patch(
          '/me',
          body: {'full_name': 'Đã Cập Nhật'},
        ) as Map<String, dynamic>;
        expect(result['full_name'], 'Đã Cập Nhật');
        expect(await storage.getToken(), 'fresh-token');
      },
    );

    test('AuthRepository forgotPassword, resetPassword and updateProfile work end-to-end', () async {
      final storage = SecureStorageService(const FlutterSecureStorage());
      await storage.saveToken('token-1');
      final requests = <Map<String, dynamic>>[];

      final api = ApiClient(
        baseUrl: 'http://localhost:8000/api',
        storage: storage,
        client: MockClient((request) async {
          final body = request.body.isEmpty
              ? <String, dynamic>{}
              : jsonDecode(request.body) as Map<String, dynamic>;
          requests.add({
            'method': request.method,
            'path': request.url.path,
            'body': body,
          });

          if (request.url.path.endsWith('/auth/forgot-password')) {
            return _jsonResponse({'message': 'Đã gửi OTP'}, 202);
          }
          if (request.url.path.endsWith('/auth/reset-password')) {
            return _jsonResponse({'message': 'Đặt lại thành công'});
          }
          if (request.method == 'PATCH' && request.url.path.endsWith('/me')) {
            return _jsonResponse(
              _sampleUserJson(
                fullName: body['full_name'] as String? ?? 'A',
                displayName: body['display_name'] as String?,
                avatarUrl: body['avatar_url'] as String?,
                dailyGoalMinutes: body['daily_goal_minutes'] as int? ?? 15,
                reminderTime: body['reminder_time'] as String?,
              ),
            );
          }
          return _jsonResponse({}, 404);
        }),
      );

      final repo = AuthRepository(
        api,
        storage,
        LocalUserRepository(DatabaseHelper()),
      );

      expect(await repo.forgotPassword('a@b.com'), 'Đã gửi OTP');
      expect(
        await repo.resetPassword(
          email: 'a@b.com',
          otp: '123456',
          newPassword: 'Password1',
        ),
        'Đặt lại thành công',
      );
      final updated = await repo.updateProfile(
        fullName: 'Tên Mới',
        clearDisplayName: true,
        avatarUrl: 'preset:lotus',
        dailyGoalMinutes: 45,
        clearReminderTime: true,
      );

      expect(updated.fullName, 'Tên Mới');
      expect(updated.displayName, isNull);
      expect(updated.avatarUrl, 'preset:lotus');
      expect(updated.dailyGoalMinutes, 45);
      expect(updated.reminderTime, isNull);

      final patchCall = requests.last['body'] as Map<String, dynamic>;
      expect(patchCall.containsKey('display_name'), isTrue);
      expect(patchCall['display_name'], isNull);
      expect(patchCall.containsKey('reminder_time'), isTrue);
      expect(patchCall['reminder_time'], isNull);
    });

    test('scoringModeProvider persists mode via SecureStorageService across restarts', () async {
      final storage = SecureStorageService(const FlutterSecureStorage());
      final c1 = ProviderContainer(
        overrides: [secureStorageProvider.overrideWithValue(storage)],
      );
      addTearDown(c1.dispose);

      expect(c1.read(scoringModeProvider), ScoringMode.preferOnline);
      await c1.read(scoringModeProvider.notifier).set(ScoringMode.offlineOnly);
      expect(c1.read(scoringModeProvider), ScoringMode.offlineOnly);
      expect(await storage.getScoringMode(), ScoringMode.offlineOnly.name);

      // Giả lập khởi động lại ứng dụng bằng ProviderContainer mới đọc cùng storage.
      final c2 = ProviderContainer(
        overrides: [secureStorageProvider.overrideWithValue(storage)],
      );
      addTearDown(c2.dispose);
      c2.read(scoringModeProvider);
      await Future<void>.delayed(Duration.zero);
      expect(c2.read(scoringModeProvider), ScoringMode.offlineOnly);
    });
  });

  group('Auth & Profile UI', () {
    testWidgets(
      'LoginScreen validates inputs, toggles password, logs in and navigates home',
      (tester) async {
        final storage = SecureStorageService(const FlutterSecureStorage());
        final currentUser = _sampleUserJson();
        final api = ApiClient(
          baseUrl: 'http://localhost:8000/api',
          storage: storage,
          client: MockClient((request) async {
            if (request.url.path.endsWith('/auth/login')) {
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              if (body['password'] == 'Wrongpass1') {
                return _jsonResponse({
                  'detail': 'Email hoặc mật khẩu không đúng',
                }, 401);
              }
              return _jsonResponse({
                'access_token': 'acc-1',
                'refresh_token': 'ref-1',
                'user': currentUser,
              });
            }
            if (request.url.path.endsWith('/me')) {
              return _jsonResponse(currentUser);
            }
            return _jsonResponse({}, 404);
          }),
        );

        final router = GoRouter(
          initialLocation: AppConstants.loginRoute,
          routes: [
            GoRoute(
              path: AppConstants.homeRoute,
              builder: (_, _) => const Scaffold(body: Text('HOME_OK')),
            ),
            GoRoute(
              path: AppConstants.loginRoute,
              builder: (_, _) => const LoginScreen(),
            ),
            GoRoute(
              path: AppConstants.registerRoute,
              builder: (_, _) => const RegisterScreen(),
            ),
            GoRoute(
              path: AppConstants.forgotPasswordRoute,
              builder: (_, _) => const ForgotPasswordScreen(),
            ),
          ],
        );

        await tester.pumpWidget(_wrapRouter(router, api, storage));
        await tester.pumpAndSettle();

        // Kiểm tra validation khi bỏ trống.
        await tester.ensureVisible(find.byKey(const Key('login-submit')));
        await tester.tap(find.byKey(const Key('login-submit')));
        await tester.pumpAndSettle();
        expect(find.text('Vui lòng nhập email'), findsOneWidget);
        expect(find.text('Vui lòng nhập mật khẩu'), findsOneWidget);

        // Kiểm tra mật khẩu yếu (chỉ có chữ, không có số).
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'hoc@chailish.vn',
        );
        await tester.enterText(find.byType(TextFormField).at(1), 'onlyletters');
        await tester.tap(find.byKey(const Key('login-submit')));
        await tester.pumpAndSettle();
        expect(find.text('Mật khẩu phải gồm cả chữ và số'), findsOneWidget);

        // Kiểm tra nút hiện/ẩn mật khẩu.
        await tester.tap(find.byTooltip('Hiện mật khẩu'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Ẩn mật khẩu'), findsOneWidget);

        // Kiểm tra đăng nhập sai mật khẩu hiển thị lỗi từ API.
        await tester.enterText(find.byType(TextFormField).at(1), 'Wrongpass1');
        await tester.tap(find.byKey(const Key('login-submit')));
        await tester.pumpAndSettle();
        expect(find.text('Email hoặc mật khẩu không đúng'), findsOneWidget);

        // Đăng nhập thành công -> chuyển về HOME_OK và lưu token.
        await tester.enterText(find.byType(TextFormField).at(1), 'Demo12345');
        await tester.tap(find.byKey(const Key('login-submit')));
        await tester.pumpAndSettle();

        expect(find.text('HOME_OK'), findsOneWidget);
        expect(await storage.getToken(), 'acc-1');
      },
    );

    testWidgets('RegisterScreen validates and registers new user', (
      tester,
    ) async {
      final storage = SecureStorageService(const FlutterSecureStorage());
      Map<String, dynamic>? registerPayload;
      final api = ApiClient(
        baseUrl: 'http://localhost:8000/api',
        storage: storage,
        client: MockClient((request) async {
          if (request.url.path.endsWith('/auth/register')) {
            registerPayload = jsonDecode(request.body) as Map<String, dynamic>;
            return _jsonResponse({
              'access_token': 'reg-acc',
              'refresh_token': 'reg-ref',
              'user': _sampleUserJson(
                email: registerPayload!['email'] as String,
                fullName: registerPayload!['full_name'] as String,
              ),
            }, 201);
          }
          return _jsonResponse({}, 404);
        }),
      );

      final router = GoRouter(
        initialLocation: AppConstants.registerRoute,
        routes: [
          GoRoute(
            path: AppConstants.homeRoute,
            builder: (_, _) => const Scaffold(body: Text('HOME_AFTER_REG')),
          ),
          GoRoute(
            path: AppConstants.registerRoute,
            builder: (_, _) => const RegisterScreen(),
          ),
          GoRoute(
            path: AppConstants.loginRoute,
            builder: (_, _) => const LoginScreen(),
          ),
        ],
      );

      await tester.pumpWidget(_wrapRouter(router, api, storage));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'Nguyễn Minh');
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'minh@chailish.vn',
      );
      await tester.enterText(find.byType(TextFormField).at(2), 'Matkhau123');
      await tester.enterText(find.byType(TextFormField).at(3), 'Khongkhop1');

      await tester.ensureVisible(find.byKey(const Key('register-submit')));
      await tester.tap(find.byKey(const Key('register-submit')));
      await tester.pumpAndSettle();
      expect(find.text('Mật khẩu xác nhận không khớp'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(3), 'Matkhau123');
      await tester.ensureVisible(find.byKey(const Key('register-submit')));
      await tester.tap(find.byKey(const Key('register-submit')));
      await tester.pumpAndSettle();

      expect(registerPayload?['email'], 'minh@chailish.vn');
      expect(registerPayload?['full_name'], 'Nguyễn Minh');
      expect(find.text('HOME_AFTER_REG'), findsOneWidget);
    });

    testWidgets('ForgotPasswordScreen requests OTP then resets password', (
      tester,
    ) async {
      final storage = SecureStorageService(const FlutterSecureStorage());
      Map<String, dynamic>? resetPayload;
      final api = ApiClient(
        baseUrl: 'http://localhost:8000/api',
        storage: storage,
        client: MockClient((request) async {
          if (request.url.path.endsWith('/auth/forgot-password')) {
            return _jsonResponse({'message': 'OTP đã được gửi'}, 202);
          }
          if (request.url.path.endsWith('/auth/reset-password')) {
            resetPayload = jsonDecode(request.body) as Map<String, dynamic>;
            return _jsonResponse({'message': 'Đặt lại mật khẩu thành công'});
          }
          return _jsonResponse({}, 404);
        }),
      );

      final router = GoRouter(
        initialLocation: AppConstants.forgotPasswordRoute,
        routes: [
          GoRoute(
            path: AppConstants.loginRoute,
            builder: (_, _) => const Scaffold(body: Text('BACK_TO_LOGIN')),
          ),
          GoRoute(
            path: AppConstants.forgotPasswordRoute,
            builder: (_, _) => const ForgotPasswordScreen(),
          ),
        ],
      );

      await tester.pumpWidget(_wrapRouter(router, api, storage));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextFormField).first,
        'hoc@chailish.vn',
      );
      await tester.ensureVisible(find.byKey(const Key('forgot-send-otp')));
      await tester.tap(find.byKey(const Key('forgot-send-otp')));
      await tester.pumpAndSettle();

      expect(find.text('OTP đã được gửi'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(0), '654321');
      await tester.enterText(find.byType(TextFormField).at(1), 'Matkhaumoi9');
      await tester.enterText(find.byType(TextFormField).at(2), 'Matkhaumoi9');
      await tester.ensureVisible(find.byKey(const Key('forgot-reset-submit')));
      await tester.tap(find.byKey(const Key('forgot-reset-submit')));
      await tester.pumpAndSettle();

      expect(resetPayload?['otp'], '654321');
      expect(resetPayload?['new_password'], 'Matkhaumoi9');
      expect(find.text('BACK_TO_LOGIN'), findsOneWidget);
    });

    testWidgets(
      'ProfileScreen edits profile, avatar preset, daily goal and reminderTime',
      (tester) async {
        final storage = SecureStorageService(const FlutterSecureStorage());
        await storage.saveToken('token-profile');
        var userJson = _sampleUserJson(
          fullName: 'Học Viên Cũ',
          displayName: 'Biệt Danh Cũ',
          avatarUrl: 'preset:panda',
          dailyGoalMinutes: 15,
          reminderTime: '19:00',
        );
        Map<String, dynamic>? lastPatch;

        final api = ApiClient(
          baseUrl: 'http://localhost:8000/api',
          storage: storage,
          client: MockClient((request) async {
            if (request.method == 'GET' && request.url.path.endsWith('/me')) {
              return _jsonResponse(userJson);
            }
            if (request.method == 'PATCH' && request.url.path.endsWith('/me')) {
              lastPatch = jsonDecode(request.body) as Map<String, dynamic>;
              userJson = _sampleUserJson(
                fullName: lastPatch!['full_name'] as String,
                displayName: lastPatch!['display_name'] as String?,
                avatarUrl: lastPatch!['avatar_url'] as String?,
                dailyGoalMinutes: lastPatch!['daily_goal_minutes'] as int,
                reminderTime: lastPatch!['reminder_time'] as String?,
              );
              return _jsonResponse(userJson);
            }
            return _jsonResponse({}, 404);
          }),
        );

        final router = GoRouter(
          initialLocation: AppConstants.profileRoute,
          routes: [
            GoRoute(
              path: AppConstants.profileRoute,
              builder: (_, _) => const ProfileScreen(),
            ),
            GoRoute(
              path: AppConstants.settingsRoute,
              builder: (_, _) => const SettingsScreen(),
            ),
            GoRoute(
              path: AppConstants.loginRoute,
              builder: (_, _) => const LoginScreen(),
            ),
          ],
        );

        await tester.pumpWidget(_wrapRouter(router, api, storage));
        await tester.pumpAndSettle();

        expect(find.text('Biệt Danh Cũ'), findsNWidgets(2));
        expect(find.text('Nhắc lúc 19:00'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('profile-full-name')),
          'Học Viên Mới',
        );
        await tester.enterText(
          find.byKey(const Key('profile-display-name')),
          'Tiểu Long',
        );

        // Chọn preset avatar Rồng.
        await tester.ensureVisible(find.text('Rồng'));
        await tester.tap(find.text('Rồng'));
        await tester.pumpAndSettle();

        // Xoá giờ nhắc nhở.
        await tester.ensureVisible(
          find.byKey(const Key('profile-reminder-clear')),
        );
        await tester.tap(find.byKey(const Key('profile-reminder-clear')));
        await tester.pumpAndSettle();
        expect(find.text('Chưa đặt giờ nhắc'), findsOneWidget);

        // Mở TimePicker và chọn OK để đặt giờ nhắc mặc định 20:00.
        await tester.tap(find.byKey(const Key('profile-reminder-text')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(find.text('Nhắc lúc 20:00'), findsOneWidget);

        await tester.ensureVisible(find.byKey(const Key('profile-save-btn')));
        await tester.tap(find.byKey(const Key('profile-save-btn')));
        await tester.pumpAndSettle();

        expect(lastPatch?['full_name'], 'Học Viên Mới');
        expect(lastPatch?['display_name'], 'Tiểu Long');
        expect(lastPatch?['avatar_url'], 'preset:dragon');
        expect(lastPatch?['reminder_time'], '20:00');
        expect(find.text('Đã lưu thay đổi hồ sơ'), findsOneWidget);
      },
    );

    testWidgets('SettingsScreen toggles scoringModeProvider and logs out', (
      tester,
    ) async {
      final storage = SecureStorageService(const FlutterSecureStorage());
      await storage.saveToken('token-set');
      await storage.saveRefreshToken('refresh-set');
      var loggedOutOnServer = false;

      final api = ApiClient(
        baseUrl: 'http://localhost:8000/api',
        storage: storage,
        client: MockClient((request) async {
          if (request.url.path.endsWith('/me')) {
            if ((await storage.getToken()) == null) {
              return _jsonResponse({}, 401);
            }
            return _jsonResponse(_sampleUserJson());
          }
          if (request.url.path.endsWith('/auth/logout')) {
            loggedOutOnServer = true;
            return http.Response('', 204);
          }
          return _jsonResponse({}, 404);
        }),
      );

      final router = GoRouter(
        initialLocation: AppConstants.settingsRoute,
        routes: [
          GoRoute(
            path: AppConstants.homeRoute,
            builder: (_, _) => const Scaffold(body: Text('HOME_AFTER_LOGOUT')),
          ),
          GoRoute(
            path: AppConstants.settingsRoute,
            builder: (_, _) => const SettingsScreen(),
          ),
          GoRoute(
            path: AppConstants.loginRoute,
            builder: (_, _) => const LoginScreen(),
          ),
        ],
      );

      await tester.pumpWidget(_wrapRouter(router, api, storage));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('scoring-mode-offline')));
      await tester.pumpAndSettle();
      expect(await storage.getScoringMode(), ScoringMode.offlineOnly.name);

      await tester.ensureVisible(find.byKey(const Key('settings-logout-btn')));
      await tester.tap(find.byKey(const Key('settings-logout-btn')));
      await tester.pumpAndSettle();

      expect(loggedOutOnServer, isTrue);
      expect(await storage.getToken(), isNull);
      expect(find.text('HOME_AFTER_LOGOUT'), findsOneWidget);
    });

    testWidgets(
      'HomeScreen opens directly without mandatory login redirect and routes to login when logged out',
      (tester) async {
        final storage = SecureStorageService(const FlutterSecureStorage());
        final api = ApiClient(
          baseUrl: 'http://localhost:8000/api',
          storage: storage,
          client: MockClient((_) async => _jsonResponse({})),
        );
        final router = createAppRouter(initialLocation: AppConstants.homeRoute);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              secureStorageProvider.overrideWithValue(storage),
              apiClientProvider.overrideWithValue(api),
              currentUserProvider.overrideWith((ref) async => null),
            ],
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Tính Năng Cốt Lõi'), findsOneWidget);
        await tester.tap(find.byIcon(CupertinoIcons.person_crop_circle));
        await tester.pumpAndSettle();
        expect(find.text('Đăng Nhập'), findsWidgets);
      },
    );

    testWidgets('HomeScreen routes account icon to /profile when logged in', (
      tester,
    ) async {
      final storage = SecureStorageService(const FlutterSecureStorage());
      await storage.saveToken('token-home');
      final api = ApiClient(
        baseUrl: 'http://localhost:8000/api',
        storage: storage,
        client: MockClient((request) async {
          if (request.url.path.endsWith('/me')) {
            return _jsonResponse(_sampleUserJson());
          }
          return _jsonResponse({});
        }),
      );
      final router = createAppRouter(initialLocation: AppConstants.homeRoute);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            secureStorageProvider.overrideWithValue(storage),
            apiClientProvider.overrideWithValue(api),
          ],
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Hồ sơ'));
      await tester.pumpAndSettle();
      expect(find.text('Hồ Sơ Cá Nhân'), findsOneWidget);
    });

    testWidgets(
      'createAppRouter(requireAuth: true) enforces auth redirect when explicitly enabled',
      (tester) async {
        final storage = SecureStorageService(const FlutterSecureStorage());
        final api = ApiClient(
          baseUrl: 'http://localhost:8000/api',
          storage: storage,
          client: MockClient((_) async => _jsonResponse({}, 404)),
        );
        final router = createAppRouter(
          requireAuth: true,
          initialLocation: AppConstants.homeRoute,
        );
        await tester.pumpWidget(_wrapRouter(router, api, storage));
        await tester.pumpAndSettle();

        expect(find.text('Đăng Nhập'), findsWidgets);
      },
    );
  });
}
