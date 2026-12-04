import 'package:chailish/core/contracts/auth_repository.dart';
import 'package:chailish/core/contracts/models/user_profile.dart';
import 'package:chailish/core/network/api_client.dart';
import 'package:chailish/core/storage/database_helper.dart';
import 'package:chailish/core/storage/local_user_repository.dart';
import 'package:chailish/core/storage/secure_storage_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  const sampleUserJson = <String, dynamic>{
    'id': 'user-1',
    'email': 'demo@chailish.dev',
    'full_name': 'Nguyen Van A',
    'display_name': 'TieuLong',
    'avatar_url': 'https://example.com/a.png',
    'level': 'HSK1',
    'daily_goal_minutes': 20,
    'reminder_time': '20:30',
    'xp_total': 350,
    'placement_done': true,
  };

  const updatedUserJson = <String, dynamic>{
    'id': 'user-1',
    'email': 'demo@chailish.dev',
    'full_name': 'Nguyen Van A Updated',
    'display_name': 'TieuLong',
    'avatar_url': 'https://example.com/a.png',
    'level': 'HSK2',
    'daily_goal_minutes': 30,
    'reminder_time': '21:00',
    'xp_total': 500,
    'placement_done': true,
  };

  group('AuthRepository - Offline Profile Cache', () {
    late DatabaseHelper databaseHelper;
    late LocalUserRepository localUsers;
    late SecureStorageService storage;
    late AuthRepository repository;

    void configureRepository(http.Client client) {
      storage = SecureStorageService(const FlutterSecureStorage());

      final api = ApiClient(
        baseUrl: 'http://localhost:8000/api',
        storage: storage,
        client: client,
      );

      repository = AuthRepository(api, storage, localUsers);
    }

    setUp(() {
      FlutterSecureStorage.setMockInitialValues({});

      databaseHelper = DatabaseHelper(
        databaseOpener: () =>
            databaseFactory.openDatabase(inMemoryDatabasePath),
      );

      localUsers = LocalUserRepository(databaseHelper);
    });

    tearDown(() async {
      await databaseHelper.close();
    });

    test('login thành công lưu UserProfile vào SQLite', () async {
      configureRepository(
        MockClient((request) async {
          expect(request.url.path, endsWith('/auth/login'));

          return http.Response(
            '{"access_token":"access-123",'
            '"refresh_token":"refresh-123",'
            '"user":${_jsonUser(sampleUserJson)}}',
            200,
          );
        }),
      );

      final user = await repository.login('demo@chailish.dev', 'password123');

      expect(user.id, 'user-1');
      expect(user.email, 'demo@chailish.dev');

      final cachedUser = await localUsers.getProfile('user-1');

      expect(cachedUser, isNotNull);
      expect(cachedUser!.fullName, 'Nguyen Van A');

      expect(await storage.getToken(), 'access-123');
      expect(await storage.getRefreshToken(), 'refresh-123');
      expect(await storage.getUserId(), 'user-1');
    });

    test('register thành công lưu UserProfile vào SQLite', () async {
      configureRepository(
        MockClient((request) async {
          expect(request.url.path, endsWith('/auth/register'));

          return http.Response(
            '{"access_token":"register-access",'
            '"refresh_token":"register-refresh",'
            '"user":${_jsonUser(sampleUserJson)}}',
            200,
          );
        }),
      );

      final user = await repository.register(
        email: 'demo@chailish.dev',
        password: 'password123',
        fullName: 'Nguyen Van A',
      );

      expect(user.id, 'user-1');

      final cachedUser = await localUsers.getProfile('user-1');

      expect(cachedUser, isNotNull);
      expect(cachedUser!.email, 'demo@chailish.dev');

      expect(await storage.getToken(), 'register-access');
      expect(await storage.getUserId(), 'user-1');
    });

    test('currentUser gọi API thành công và cập nhật SQLite', () async {
      configureRepository(
        MockClient((request) async {
          expect(request.url.path, endsWith('/me'));
          expect(request.headers['Authorization'], 'Bearer access-123');

          return http.Response(_jsonUser(sampleUserJson), 200);
        }),
      );

      await storage.saveToken('access-123');

      final user = await repository.currentUser();

      expect(user, isNotNull);
      expect(user!.id, 'user-1');

      final cachedUser = await localUsers.getProfile('user-1');

      expect(cachedUser, isNotNull);
      expect(cachedUser!.fullName, 'Nguyen Van A');
      expect(await storage.getUserId(), 'user-1');
    });

    test('mất mạng thì currentUser đọc hồ sơ từ SQLite', () async {
      configureRepository(
        MockClient((request) async {
          throw http.ClientException('No Internet connection');
        }),
      );

      await storage.saveToken('access-123');
      await storage.saveUserId('user-1');
      await localUsers.saveProfile(UserProfile.fromJson(sampleUserJson));

      final user = await repository.currentUser();

      expect(user, isNotNull);
      expect(user!.id, 'user-1');
      expect(user.fullName, 'Nguyen Van A');
      expect(user.email, 'demo@chailish.dev');
    });

    test(
      'mất kết nối khi refresh token thì currentUser vẫn đọc hồ sơ SQLite',
      () async {
        configureRepository(
          MockClient((request) async {
            if (request.url.path.endsWith('/me')) {
              return http.Response('{"detail":"Token expired"}', 401);
            }

            if (request.url.path.endsWith('/auth/refresh')) {
              throw http.ClientException('No Internet connection');
            }

            return http.Response('{}', 404);
          }),
        );

        await storage.saveToken('expired-access');
        await storage.saveRefreshToken('valid-refresh');
        await storage.saveUserId('user-1');

        await localUsers.saveProfile(UserProfile.fromJson(sampleUserJson));

        final user = await repository.currentUser();

        // Phải lấy được hồ sơ đã lưu trong SQLite.
        expect(user, isNotNull);
        expect(user!.id, 'user-1');
        expect(user.fullName, 'Nguyen Van A');

        // Không được xóa phiên đăng nhập chỉ vì mất Internet.
        expect(await storage.getToken(), 'expired-access');
        expect(await storage.getRefreshToken(), 'valid-refresh');
        expect(await storage.getUserId(), 'user-1');
      },
    );

    test('HTTP 401 không sử dụng cache và xóa phiên đăng nhập', () async {
      configureRepository(
        MockClient((request) async {
          return http.Response('{"detail":"Token expired"}', 401);
        }),
      );

      await storage.saveToken('expired-access');
      await storage.saveUserId('user-1');
      await storage.saveRefreshToken('expired-refresh');

      await localUsers.saveProfile(UserProfile.fromJson(sampleUserJson));

      final user = await repository.currentUser();

      expect(user, isNull);
      expect(await storage.getToken(), isNull);
      expect(await storage.getRefreshToken(), isNull);
      expect(await storage.getUserId(), isNull);
    });

    test('updateProfile thành công cập nhật hồ sơ trong SQLite', () async {
      configureRepository(
        MockClient((request) async {
          expect(request.method, 'PATCH');
          expect(request.url.path, endsWith('/me'));

          return http.Response(_jsonUser(updatedUserJson), 200);
        }),
      );

      await storage.saveToken('access-123');

      await localUsers.saveProfile(UserProfile.fromJson(sampleUserJson));

      final user = await repository.updateProfile(
        fullName: 'Nguyen Van A Updated',
        dailyGoalMinutes: 30,
        reminderTime: '21:00',
      );

      expect(user.fullName, 'Nguyen Van A Updated');
      expect(user.dailyGoalMinutes, 30);

      final cachedUser = await localUsers.getProfile('user-1');

      expect(cachedUser, isNotNull);
      expect(cachedUser!.fullName, 'Nguyen Van A Updated');
      expect(cachedUser.dailyGoalMinutes, 30);
      expect(cachedUser.reminderTime, '21:00');
      expect(cachedUser.xpTotal, 500);
    });
  });
}

String _jsonUser(Map<String, dynamic> user) {
  return '{"id":"${user['id']}",'
      '"email":"${user['email']}",'
      '"full_name":"${user['full_name']}",'
      '"display_name":"${user['display_name']}",'
      '"avatar_url":"${user['avatar_url']}",'
      '"level":"${user['level']}",'
      '"daily_goal_minutes":${user['daily_goal_minutes']},'
      '"reminder_time":"${user['reminder_time']}",'
      '"xp_total":${user['xp_total']},'
      '"placement_done":${user['placement_done']}}';
}
