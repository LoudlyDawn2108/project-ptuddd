import 'dart:convert';
import 'dart:io';

import 'package:chailish/core/constants/app_constants.dart';
import 'package:chailish/core/contracts/models/learning_event.dart';
import 'package:chailish/core/contracts/outbox.dart';
import 'package:chailish/core/contracts/progress_service.dart';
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

  group('LocalProgressService with SQLite', () {
    late DatabaseHelper databaseHelper;
    late SecureStorageService storage;
    late ApiClient api;

    setUp(() {
      FlutterSecureStorage.setMockInitialValues({});
      databaseHelper = DatabaseHelper(
        databaseOpener: () => databaseFactory.openDatabase(inMemoryDatabasePath),
      );
      storage = SecureStorageService(const FlutterSecureStorage());
      api = ApiClient(
        baseUrl: 'http://x/api',
        storage: storage,
        client: MockClient((_) async => http.Response('[]', 200)),
      );
    });

    tearDown(() async {
      await databaseHelper.close();
    });

    test('record lưu đầy đủ các trường LearningEvent vào local_events', () async {
      final outbox = SQLiteOutbox(databaseHelper, api);
      final progress = LocalProgressService(outbox, api, databaseHelper);
      addTearDown(() {
        progress.dispose();
        outbox.dispose();
      });

      final event = LearningEvent(
        id: 'evt-1',
        type: LearningEventType.characterWritten,
        occurredAt: DateTime.utc(2026, 11, 25, 10, 30),
        xp: 5,
        durationSec: 45,
        score: 91.5,
        refId: '好',
        data: const {'mode': 'free', 'wrong_strokes': 1},
      );

      await progress.record(event);
      expect(await outbox.pendingCount(), 1);

      final db = await databaseHelper.database;
      final rows = await db.query('local_events');
      expect(rows, hasLength(1));
      expect(rows.first['id'], 'evt-1');
      expect(rows.first['type'], 'character_written');
      expect(rows.first['xp'], 5);
      expect(rows.first['duration_sec'], 45);
      expect(rows.first['score'], 91.5);
      expect(rows.first['ref_id'], '好');
      expect(
        jsonDecode(rows.first['data'] as String),
        {'mode': 'free', 'wrong_strokes': 1},
      );
    });

    test('local_events khôi phục đầy đủ sau khi mở lại database', () async {
      final tempDir = await Directory.systemTemp.createTemp('chailish_events_');
      final dbPath = p.join(tempDir.path, 'progress.db');

      final firstHelper = DatabaseHelper(
        databaseOpener: () => databaseFactory.openDatabase(dbPath),
      );
      final firstProgress = LocalProgressService(
        MemoryOutbox(api),
        api,
        firstHelper,
      );

      final event = LearningEvent(
        id: 'persisted-evt',
        type: LearningEventType.pronunciationScored,
        occurredAt: DateTime.utc(2026, 11, 26, 8),
        xp: 5,
        durationSec: 30,
        score: 94.0,
        refId: '你好',
        data: const {'source': 'offline'},
      );

      await firstProgress.record(event);
      firstProgress.dispose();
      await firstHelper.close();

      final secondHelper = DatabaseHelper(
        databaseOpener: () => databaseFactory.openDatabase(dbPath),
      );
      final secondProgress = LocalProgressService(
        MemoryOutbox(api),
        api,
        secondHelper,
      );

      try {
        await secondProgress.ready;
        expect(secondProgress.events, hasLength(1));
        final restored = secondProgress.events.single;
        expect(restored.id, event.id);
        expect(restored.type, LearningEventType.pronunciationScored);
        expect(restored.xp, 5);
        expect(restored.durationSec, 30);
        expect(restored.score, 94.0);
        expect(restored.refId, '你好');
        expect(restored.data, {'source': 'offline'});
      } finally {
        secondProgress.dispose();
        await secondHelper.close();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });

    test('pullFromServer lưu vào SQLite và ghi đè sự kiện trùng id', () async {
      FlutterSecureStorage.setMockInitialValues({
        AppConstants.tokenKey: 'access-token',
      });
      final syncedAt = DateTime.utc(2026, 11, 27, 12);
      final serverApi = ApiClient(
        baseUrl: 'http://x/api',
        storage: SecureStorageService(const FlutterSecureStorage()),
        client: MockClient(
          (_) async => http.Response(
            jsonEncode([
              {
                'id': 'evt-same',
                'type': 'lesson_completed',
                'occurred_at': DateTime.utc(2026, 11, 27, 11).toIso8601String(),
                'synced_at': syncedAt.toIso8601String(),
                'xp': 0,
                'duration_sec': 120,
                'score': 90,
                'ref_id': 'hsk1-greetings-01',
                'data': null,
              },
            ]),
            200,
          ),
        ),
      );

      final outbox = MemoryOutbox(serverApi);
      final progress = LocalProgressService(outbox, serverApi, databaseHelper);
      addTearDown(() {
        progress.dispose();
        outbox.dispose();
      });

      await progress.addAll([
        LearningEvent(
          id: 'evt-same',
          type: LearningEventType.lessonCompleted,
          xp: 20,
          durationSec: 120,
          score: 90,
          refId: 'hsk1-greetings-01',
        ),
      ]);

      expect(await progress.pullFromServer(accountId: 'user-1'), 0);
      expect(progress.hasCompleteServerHistory, isTrue);
      expect(progress.events.single.xp, 0);
      expect(progress.events.single.syncedAt, syncedAt.toLocal());

      final db = await databaseHelper.database;
      final rows = await db.query('local_events', where: 'id = ?', whereArgs: ['evt-same']);
      expect(rows.single['xp'], 0);
      expect(rows.single['synced_at'], syncedAt.toIso8601String());
    });

    test('clearLocal xoá sạch cả RAM lẫn bảng local_events', () async {
      final outbox = MemoryOutbox(api);
      final progress = LocalProgressService(outbox, api, databaseHelper);
      addTearDown(() {
        progress.dispose();
        outbox.dispose();
      });

      await progress.addAll([
        LearningEvent(type: LearningEventType.studySession, xp: 1),
        LearningEvent(type: LearningEventType.srsReview, xp: 2),
      ]);

      progress.clearLocal();
      expect(progress.events, isEmpty);

      await progress.flushPendingWrites();
      final db = await databaseHelper.database;
      final rows = await db.query('local_events');
      expect(rows, isEmpty);
    });
  });
}
