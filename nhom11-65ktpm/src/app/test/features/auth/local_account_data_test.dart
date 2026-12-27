import 'dart:convert';
import 'dart:io';

import 'package:chailish/core/contracts/contracts.dart';
import 'package:chailish/core/network/api_client.dart';
import 'package:chailish/core/storage/database_helper.dart';
import 'package:chailish/core/storage/secure_storage_service.dart';
import 'package:chailish/features/auth/application/local_account_data.dart';
import 'package:chailish/features/flashcard/data/local_srs_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

http.Response _json(Object data) =>
    http.Response(jsonEncode(data), 200, headers: const {'content-type': 'application/json; charset=utf-8'});

const _word = Word(code: 'w1', hanzi: '你好', pinyin: 'nǐ hǎo', meaningVi: 'xin chào', lessonCode: 'hsk1-01');

class _Lessons extends LessonRepository {
  @override
  Future<List<Lesson>> lessons() async => const [
    Lesson(id: 1, code: 'hsk1-01', level: 'HSK1', order: 1, title: 'Bài 1', words: [_word]),
  ];

  @override
  Future<Lesson?> lessonById(int id) async => (await lessons()).where((l) => l.id == id).firstOrNull;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late DatabaseHelper db;
  late ProviderContainer container;
  late bool online;

  /// Sự kiện server đã nhận, theo tài khoản (token = id người dùng).
  late Map<String, List<Map<String, dynamic>>> server;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    online = true;
    server = {};
    db = DatabaseHelper(
      databaseOpener: () =>
          databaseFactory.openDatabase(inMemoryDatabasePath, options: OpenDatabaseOptions(singleInstance: false)),
    );
    final storage = SecureStorageService(const FlutterSecureStorage());
    final api = ApiClient(
      baseUrl: 'http://x/api',
      storage: storage,
      client: MockClient((request) async {
        if (!online) throw const SocketException('mất mạng');
        final user = request.headers['Authorization']?.replaceFirst('Bearer ', '') ?? '';
        final body = request.body.isEmpty ? null : jsonDecode(request.body) as Map<String, dynamic>;
        switch (request.url.path) {
          case '/api/auth/login':
            final id = (body!['email'] as String).split('@').first;
            return _json({
              'access_token': id,
              'refresh_token': 'r',
              'user': {'id': id, 'email': body['email'], 'full_name': id},
            });
          case '/api/events' when request.method == 'POST':
            (server[user] ??= []).addAll((body!['events'] as List).cast<Map<String, dynamic>>());
            return _json({});
          case '/api/sync/pull':
            return _json({'srs_cards': [], 'writing_attempts': [], 'events': server[user] ?? []});
          default:
            return _json({});
        }
      }),
    );
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        secureStorageProvider.overrideWithValue(storage),
        apiClientProvider.overrideWithValue(api),
        lessonRepositoryProvider.overrideWithValue(_Lessons()),
        srsServiceProvider.overrideWith((ref) => ref.watch(localSrsServiceProvider)),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  LocalAccountData data() => container.read(localAccountDataProvider);
  List<LearningEvent> events() => container.read(progressServiceProvider).events;
  Future<int> dueCards() => container.read(srsServiceProvider).dueCount();

  Future<void> login(String id) async {
    final user = await container.read(authRepositoryProvider).login('$id@x.vn', 'matkhau1');
    await data().switchTo(user.id);
    await data().restore();
  }

  Future<void> logout() async {
    await data().flushPending();
    await container.read(authRepositoryProvider).logout();
    await data().clear();
  }

  Future<void> completeLesson() async {
    await container
        .read(progressServiceProvider)
        .record(LearningEvent(type: LearningEventType.lessonCompleted, refId: 'hsk1-01', score: 90, xp: 20));
    await container.read(srsServiceProvider).addWords(const [_word]);
  }

  test('đăng xuất thì máy sạch, tài khoản khác không thấy tiến độ cũ', () async {
    await login('an');
    await completeLesson();
    expect(await dueCards(), 3);

    await logout();
    expect(events(), isEmpty);
    expect(await dueCards(), 0);

    await login('binh');
    expect(events(), isEmpty);
    expect(await dueCards(), 0);
    expect(server['an'], hasLength(1));
    expect(server['binh'], isNull);
  });

  test('đăng nhập lại thì có đủ tiến độ và thẻ ôn', () async {
    await login('an');
    await completeLesson();
    await logout();

    await login('an');
    expect(events().single.refId, 'hsk1-01');
    expect(await dueCards(), 3);
  });

  test('học khi là khách rồi đăng nhập thì tiến độ được giữ và gửi lên tài khoản', () async {
    await completeLesson();
    await login('an');
    expect(events(), hasLength(1));
    expect(await dueCards(), 3);
    expect(server['an'], hasLength(1));
  });

  test('phiên hết hạn rồi người khác đăng nhập: không gửi kết quả của người trước cho họ', () async {
    await login('an');
    online = false;
    await completeLesson();
    expect(await data().flushPending(), greaterThan(0));
    await container.read(secureStorageProvider).clearAuth();

    online = true;
    await login('binh');
    expect(events(), isEmpty);
    expect(server['binh'], isNull);
  });
}
