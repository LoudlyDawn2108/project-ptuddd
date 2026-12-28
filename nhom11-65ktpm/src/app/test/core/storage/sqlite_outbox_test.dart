import 'dart:convert';
import 'dart:io';

import 'package:chailish/core/contracts/outbox.dart';
import 'package:chailish/core/network/api_client.dart';
import 'package:chailish/core/storage/database_helper.dart';
import 'package:chailish/core/storage/secure_storage_service.dart';
import 'package:chailish/core/storage/sqlite_outbox.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('SQLiteOutbox', () {
    late DatabaseHelper databaseHelper;
    late SecureStorageService storage;
    late List<http.Request> sent;
    late ApiClient api;

    setUp(() {
      FlutterSecureStorage.setMockInitialValues({});
      databaseHelper = DatabaseHelper(
        databaseOpener: () => databaseFactory.openDatabase(inMemoryDatabasePath),
      );
      storage = SecureStorageService(const FlutterSecureStorage());
      sent = [];
      api = ApiClient(
        baseUrl: 'http://x/api',
        storage: storage,
        client: MockClient((request) async {
          sent.add(request);
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (request.url.path.endsWith('/events')) {
            final events = body['events'] as List;
            return http.Response(
              jsonEncode({
                'accepted': events.length,
                'duplicates': 0,
                'xp_total': events.length,
                'current_streak': 1,
                'longest_streak': 1,
              }),
              200,
            );
          }
          final items = body['items'] as List;
          return http.Response(
            jsonEncode({
              'accepted': items.length,
              'updated': 0,
              'synced_at': DateTime.now().toUtc().toIso8601String(),
            }),
            200,
          );
        }),
      );
    });

    tearDown(() async {
      await databaseHelper.close();
    });

    test('enqueue lưu dữ liệu vào sync_outbox và phát pendingChanges', () async {
      final outbox = SQLiteOutbox(databaseHelper, api);
      addTearDown(outbox.dispose);

      final counts = <int>[];
      final sub = outbox.pendingChanges.listen(counts.add);
      addTearDown(sub.cancel);

      await outbox.enqueue(
        OutboxItem(
          id: 'item-1',
          kind: 'event',
          payload: {'id': 'event-1', 'type': 'study_session'},
        ),
      );
      await outbox.flush();

      expect(await outbox.pendingCount(), 1);
      expect(counts, contains(1));

      final db = await databaseHelper.database;
      final rows = await db.query('sync_outbox');
      expect(rows, hasLength(1));
      expect(rows.first['id'], 'item-1');
      expect(rows.first['kind'], 'event');
      final payload = jsonDecode(rows.first['payload'] as String) as Map;
      expect(payload['id'], 'event-1');
    });

    test('enqueue cùng id ghi đè payload mới nhất không lỗi PK', () async {
      final outbox = SQLiteOutbox(databaseHelper, api);
      addTearDown(outbox.dispose);

      await outbox.enqueue(
        OutboxItem(
          id: 'card-1',
          kind: 'srs_card',
          payload: {'id': 'card-1', 'repetitions': 1},
        ),
      );
      await outbox.enqueue(
        OutboxItem(
          id: 'card-1',
          kind: 'srs_card',
          payload: {'id': 'card-1', 'repetitions': 2},
        ),
      );

      expect(await outbox.pendingCount(), 1);
      final db = await databaseHelper.database;
      final rows = await db.query('sync_outbox');
      final payload = jsonDecode(rows.first['payload'] as String) as Map;
      expect(payload['repetitions'], 2);
    });

    test('event được gửi lên API theo lô ≤ 200 và xoá sau khi thành công', () async {
      final outbox = SQLiteOutbox(databaseHelper, api);
      addTearDown(outbox.dispose);

      for (var i = 0; i < 205; i++) {
        await outbox.enqueue(
          OutboxItem(
            id: 'event-$i',
            kind: 'event',
            payload: {'id': 'event-$i', 'type': 'study_session'},
          ),
        );
      }

      // Chờ lượt flush khi chưa đăng nhập kết thúc rồi mới đăng nhập và flush lô.
      await outbox.flush();
      expect(sent, isEmpty);

      await storage.saveToken('token');
      await outbox.flush();

      expect(sent, hasLength(2));
      expect(sent.first.url.path, '/api/events');
      expect(sent.first.headers['Authorization'], 'Bearer token');
      expect((jsonDecode(sent[0].body)['events'] as List), hasLength(200));
      expect((jsonDecode(sent[1].body)['events'] as List), hasLength(5));
      expect(await outbox.pendingCount(), 0);
    });

    test('chưa đăng nhập thì giữ lại item trong hàng đợi không báo lỗi', () async {
      final outbox = SQLiteOutbox(databaseHelper, api);
      addTearDown(outbox.dispose);

      await outbox.enqueue(
        OutboxItem(kind: 'event', payload: {'id': 'event-3'}),
      );
      await outbox.enqueue(
        OutboxItem(kind: 'srs_card', payload: {'id': 'card-3'}),
      );
      await outbox.flush();

      expect(sent, isEmpty);
      expect(await outbox.pendingCount(), 2);
    });

    test(
      'gom nhóm theo kind: event tới /events; srs_card, writing_attempt, pronunciation_attempt tới /sync/push',
      () async {
        final outbox = SQLiteOutbox(databaseHelper, api);
        addTearDown(outbox.dispose);

        await outbox.enqueue(
          OutboxItem(
            id: 'ev-1',
            kind: 'event',
            payload: {'id': 'ev-1', 'type': 'study_session'},
          ),
        );
        await outbox.enqueue(
          OutboxItem(
            id: 'srs-1',
            kind: 'srs_card',
            payload: {'word_key': 'hsk1-greetings-01/ni-hao'},
          ),
        );
        await outbox.enqueue(
          OutboxItem(
            id: 'srs-2',
            kind: 'srs_card',
            payload: {'word_key': 'hsk1-greetings-01/xiexie'},
          ),
        );
        await outbox.enqueue(
          OutboxItem(
            id: 'w-1',
            kind: 'writing_attempt',
            payload: {'hanzi': '好', 'mode': 'free', 'score': 90},
          ),
        );
        await outbox.enqueue(
          OutboxItem(
            id: 'p-1',
            kind: 'pronunciation_attempt',
            payload: {
              'reference_text': '你好',
              'mode': 'offline',
              'overall_score': 88,
            },
          ),
        );

        await storage.saveToken('token');
        await outbox.flush();

        expect(await outbox.pendingCount(), 0);
        expect(sent, hasLength(4));
        expect(sent[0].url.path, '/api/events');
        expect((jsonDecode(sent[0].body)['events'] as List), hasLength(1));

        final syncRequests = sent.skip(1).toList();
        expect(
          syncRequests.every((req) => req.url.path == '/api/sync/push'),
          isTrue,
        );
        final byKind = <String, List<dynamic>>{};
        for (final req in syncRequests) {
          final items = jsonDecode(req.body)['items'] as List;
          final kind = (items.first as Map)['kind'] as String;
          byKind[kind] = items;
        }
        expect(byKind['srs_card'], hasLength(2));
        expect(byKind['writing_attempt'], hasLength(1));
        expect(byKind['pronunciation_attempt'], hasLength(1));
      },
    );

    group('sau khi server sống lại', () {
      late int Function(String id) statusFor;
      late List<String> delivered;
      late ApiClient flakyApi;

      OutboxItem item(String id) =>
          OutboxItem(id: id, kind: 'srs_card', payload: {'id': id}, createdAt: DateTime.utc(2026, 1, 1));

      setUp(() async {
        await storage.saveToken('t');
        delivered = [];
        flakyApi = ApiClient(
          baseUrl: 'http://x/api',
          storage: storage,
          client: MockClient((request) async {
            final ids = [for (final i in (jsonDecode(request.body) as Map)['items'] as List) (i as Map)['id'] as String];
            final status = ids.map(statusFor).firstWhere((s) => s != 200, orElse: () => 200);
            if (status == 200) delivered.addAll(ids);
            return http.Response('{}', status);
          }),
        );
      });

      test('gửi được một mục thì các mục đang chờ thử lại đi ngay', () async {
        final outbox = SQLiteOutbox(databaseHelper, flakyApi, backoffCalculator: (_) => const Duration(minutes: 5));
        addTearDown(outbox.dispose);
        statusFor = (_) => 503;
        await outbox.enqueue(item('a'));
        await outbox.flush();
        expect(outbox.nextRetryAtFor('a'), isNotNull);

        statusFor = (_) => 200;
        await outbox.enqueue(item('b'));
        await outbox.flush();
        expect(delivered, containsAll(['a', 'b']));
        expect(await outbox.pendingCount(), 0);
      });

      test('hẹn thử lại của mục sau không làm mất hẹn của mục trước', () async {
        final delays = [const Duration(milliseconds: 2200), const Duration(seconds: 1)];
        final outbox = SQLiteOutbox(databaseHelper, flakyApi, backoffCalculator: (_) => delays.removeAt(0));
        addTearDown(outbox.dispose);
        statusFor = (_) => 422; // server từ chối: phải chờ đúng giờ của từng mục
        await outbox.enqueue(item('a'));
        await outbox.flush();
        await outbox.enqueue(item('b'));
        await outbox.flush();
        expect(delays, isEmpty);

        statusFor = (_) => 200;
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        expect(delivered, ['b']);
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        expect(delivered, ['b', 'a']);
        expect(await outbox.pendingCount(), 0);
      });
    });

    test('defaultBackoff tăng theo cấp số nhân 2s, 4s, 8s... tối đa 5 phút', () {
      expect(SQLiteOutbox.defaultBackoff(1), const Duration(seconds: 2));
      expect(SQLiteOutbox.defaultBackoff(2), const Duration(seconds: 4));
      expect(SQLiteOutbox.defaultBackoff(3), const Duration(seconds: 8));
      expect(SQLiteOutbox.defaultBackoff(4), const Duration(seconds: 16));
      expect(SQLiteOutbox.defaultBackoff(8), const Duration(seconds: 256));
      expect(SQLiteOutbox.defaultBackoff(9), const Duration(minutes: 5));
      expect(SQLiteOutbox.defaultBackoff(20), const Duration(minutes: 5));
    });

    test(
      'retry backoff tránh gọi API liên tục khi lỗi và cho phép cấu hình backoffCalculator',
      () async {
        await storage.saveToken('token');
        var now = DateTime.utc(2026, 11, 30, 8, 0, 0);
        var fail = true;
        var calls = 0;

        final flakeyApi = ApiClient(
          baseUrl: 'http://x/api',
          storage: storage,
          client: MockClient((request) async {
            calls++;
            if (fail) {
              return http.Response(jsonEncode({'detail': 'err'}), 500);
            }
            return http.Response(
              jsonEncode({
                'accepted': 1,
                'updated': 0,
                'synced_at': now.toIso8601String(),
              }),
              200,
            );
          }),
        );

        final backoffCalls = <int>[];
        final outbox = SQLiteOutbox(
          databaseHelper,
          flakeyApi,
          clock: () => now,
          backoffCalculator: (attempts) {
            backoffCalls.add(attempts);
            return Duration(seconds: attempts * 5);
          },
        );
        addTearDown(outbox.dispose);

        await outbox.enqueue(
          OutboxItem(
            id: 'w-retry',
            kind: 'writing_attempt',
            payload: {'hanzi': '你', 'mode': 'trace', 'score': 85},
          ),
        );
        await outbox.flush();

        expect(calls, 1);
        expect(backoffCalls, [1]);
        expect(outbox.nextRetryAtFor('w-retry'), now.add(const Duration(seconds: 5)));

        // Gọi flush ngay lập tức khi chưa hết thời gian backoff -> không gọi API.
        now = now.add(const Duration(seconds: 3));
        await outbox.flush();
        expect(calls, 1);

        // Hết 5s -> thử lại (lần 2 vẫn lỗi, backoff tăng lên 10s).
        now = now.add(const Duration(seconds: 2));
        await outbox.flush();
        expect(calls, 2);
        expect(backoffCalls, [1, 2]);
        expect(outbox.nextRetryAtFor('w-retry'), now.add(const Duration(seconds: 10)));

        // Gọi trước 10s -> bị bỏ qua.
        now = now.add(const Duration(seconds: 9));
        await outbox.flush();
        expect(calls, 2);

        // Đủ 10s và server ổn định -> gửi thành công và xoá khỏi hàng đợi.
        fail = false;
        now = now.add(const Duration(seconds: 1));
        await outbox.flush();
        expect(calls, 3);
        expect(await outbox.pendingCount(), 0);
      },
    );

    test('API thất bại thì giữ dữ liệu và tăng attempts', () async {
      await storage.saveToken('token');
      final failingApi = ApiClient(
        baseUrl: 'http://x/api',
        storage: storage,
        client: MockClient(
          (_) async => http.Response(jsonEncode({'detail': 'err'}), 500),
        ),
      );
      final outbox = SQLiteOutbox(databaseHelper, failingApi);
      addTearDown(outbox.dispose);

      await outbox.enqueue(
        OutboxItem(kind: 'event', payload: {'id': 'event-4'}),
      );
      await outbox.flush();

      expect(await outbox.pendingCount(), 1);
      final db = await databaseHelper.database;
      final rows = await db.query('sync_outbox');
      expect(rows.first['attempts'], greaterThan(0));
    });

    test('dữ liệu Outbox tồn tại sau khi đóng và mở lại database', () async {
      final tempDir = await Directory.systemTemp.createTemp('chailish_outbox_');
      final dbPath = p.join(tempDir.path, 'outbox_test.db');

      DatabaseHelper? firstHelper;
      DatabaseHelper? secondHelper;
      SQLiteOutbox? firstOutbox;
      SQLiteOutbox? secondOutbox;

      try {
        firstHelper = DatabaseHelper(
          databaseOpener: () => databaseFactory.openDatabase(dbPath),
        );
        firstOutbox = SQLiteOutbox(firstHelper, api);

        await firstOutbox.enqueue(
          OutboxItem(kind: 'event', payload: {'id': 'persistent-event'}),
        );
        await firstOutbox.flush();
        expect(await firstOutbox.pendingCount(), 1);

        firstOutbox.dispose();
        firstOutbox = null;
        await firstHelper.close();
        firstHelper = null;

        secondHelper = DatabaseHelper(
          databaseOpener: () => databaseFactory.openDatabase(dbPath),
        );
        secondOutbox = SQLiteOutbox(secondHelper, api);

        expect(await secondOutbox.pendingCount(), 1);
        final db = await secondHelper.database;
        final rows = await db.query('sync_outbox');
        final payload = jsonDecode(rows.first['payload'] as String) as Map;
        expect(payload['id'], 'persistent-event');
      } finally {
        firstOutbox?.dispose();
        secondOutbox?.dispose();
        await firstHelper?.close();
        await secondHelper?.close();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });
  });
}
