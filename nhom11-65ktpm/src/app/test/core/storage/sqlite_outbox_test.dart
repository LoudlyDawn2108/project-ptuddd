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
          final events = jsonDecode(request.body)['events'] as List;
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

    test('event được gửi lên API theo lô và xoá sau khi thành công', () async {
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

    test('chưa đăng nhập thì giữ lại item trong hàng đợi', () async {
      final outbox = SQLiteOutbox(databaseHelper, api);
      addTearDown(outbox.dispose);

      await outbox.enqueue(
        OutboxItem(kind: 'event', payload: {'id': 'event-3'}),
      );
      await outbox.flush();

      expect(sent, isEmpty);
      expect(await outbox.pendingCount(), 1);
    });

    test('kind khác event vẫn được giữ lại cho #25', () async {
      await storage.saveToken('token');
      final outbox = SQLiteOutbox(databaseHelper, api);
      addTearDown(outbox.dispose);

      await outbox.enqueue(
        OutboxItem(kind: 'writing_attempt', payload: {'id': 'writing-1'}),
      );
      await outbox.enqueue(
        OutboxItem(kind: 'srs_card', payload: {'id': 'card-1'}),
      );
      await outbox.flush();

      expect(sent, isEmpty);
      expect(await outbox.pendingCount(), 2);
    });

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
