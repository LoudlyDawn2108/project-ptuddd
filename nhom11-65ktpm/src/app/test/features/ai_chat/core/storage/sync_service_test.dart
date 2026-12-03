import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:chailish/core/contracts/models/lesson.dart';
import 'package:chailish/core/contracts/models/srs_card.dart';
import 'package:chailish/core/contracts/outbox.dart';
import 'package:chailish/core/contracts/progress_service.dart';
import 'package:chailish/core/network/api_client.dart';
import 'package:chailish/core/storage/database_helper.dart';
import 'package:chailish/core/storage/local_user_repository.dart';
import 'package:chailish/core/storage/secure_storage_service.dart';
import 'package:chailish/core/storage/sqlite_outbox.dart';
import 'package:chailish/features/flashcard/data/srs_card_store.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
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

  group('SyncService', () {
    late DatabaseHelper databaseHelper;
    late SecureStorageService storage;
    late LocalUserRepository userRepository;

    setUp(() {
      FlutterSecureStorage.setMockInitialValues({});
      databaseHelper = DatabaseHelper(
        databaseOpener: () => databaseFactory.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(singleInstance: false),
        ),
      );
      storage = SecureStorageService(const FlutterSecureStorage());
      userRepository = LocalUserRepository(databaseHelper);
    });

    tearDown(() async {
      await databaseHelper.close();
    });

    test(
      'offline -> online: onNetworkRestored() flush hết toàn bộ hàng đợi',
      () async {
        await storage.saveToken('token');
        var online = false;
        final sentPaths = <String>[];

        final api = ApiClient(
          baseUrl: 'http://x/api',
          storage: storage,
          client: MockClient((request) async {
            if (!online) {
              throw const SocketException('Mất mạng');
            }

            sentPaths.add(request.url.path);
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
                headers: {'content-type': 'application/json; charset=utf-8'},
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

        final outbox = SQLiteOutbox(databaseHelper, api);

        final syncService = SyncService(
          outbox,
          api,
          databaseHelper,
          userRepository: userRepository,
          attachLifecycle: false,
        );

        addTearDown(() {
          syncService.dispose();
          outbox.dispose();
        });

        await outbox.enqueue(
          OutboxItem(
            id: 'ev-offline',
            kind: 'event',
            payload: {'id': 'ev-offline', 'type': 'study_session'},
          ),
        );

        await outbox.enqueue(
          OutboxItem(
            id: 'srs-offline',
            kind: 'srs_card',
            payload: {'word_key': 'hsk1-greetings-01/ni-hao'},
          ),
        );

        await outbox.enqueue(
          OutboxItem(
            id: 'writing-offline',
            kind: 'writing_attempt',
            payload: {'hanzi': '你好', 'mode': 'free', 'score': 92},
          ),
        );

        await outbox.flush();

        expect(sentPaths, isEmpty);
        expect(await outbox.pendingCount(), 3);

        // Khi mạng được khôi phục, bỏ qua backoff và đồng bộ ngay.
        online = true;
        await syncService.onNetworkRestored();

        expect(await outbox.pendingCount(), 0);
        expect(sentPaths, contains('/api/events'));

        expect(
          sentPaths.where((path) => path == '/api/sync/push'),
          hasLength(2),
        );
      },
    );

    test('AppLifecycleListener tự động flush khi app resume', () async {
      await storage.saveToken('token');
      final sent = <String>[];

      final api = ApiClient(
        baseUrl: 'http://x/api',
        storage: storage,
        client: MockClient((request) async {
          sent.add(request.url.path);

          return http.Response(
            jsonEncode({
              'accepted': 1,
              'updated': 0,
              'synced_at': DateTime.now().toUtc().toIso8601String(),
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );

      final outbox = SQLiteOutbox(databaseHelper, api);

      final syncService = SyncService(
        outbox,
        api,
        databaseHelper,
        userRepository: userRepository,
      );

      addTearDown(() {
        syncService.dispose();
        outbox.dispose();
      });

      final db = await databaseHelper.database;

      await db.insert('sync_outbox', {
        'id': 'resume-item-1',
        'kind': 'writing_attempt',
        'payload': jsonEncode({'hanzi': '你好', 'mode': 'trace', 'score': 95}),
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'attempts': 0,
      });

      final binding = TestWidgetsFlutterBinding.instance;

      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);

      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

      final deadline = DateTime.now().add(const Duration(seconds: 2));

      while (DateTime.now().isBefore(deadline)) {
        if (sent.isNotEmpty && await outbox.pendingCount() == 0) {
          break;
        }

        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      expect(sent, ['/api/sync/push']);
      expect(await outbox.pendingCount(), 0);
    });

    test('ConnectivityListener tự động flush khi mạng chuyển từ offline sang online', () async {
      await storage.saveToken('token');

      final sentPaths = <String>[];

      final connectivityController =
          StreamController<List<ConnectivityResult>>.broadcast();

      final api = ApiClient(
        baseUrl: 'http://x/api',
        storage: storage,
        client: MockClient((request) async {
          sentPaths.add(request.url.path);

          return http.Response(
            jsonEncode({
              'accepted': 1,
              'updated': 0,
              'synced_at': DateTime.now().toUtc().toIso8601String(),
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );

      final outbox = SQLiteOutbox(databaseHelper, api);

      final syncService = SyncService(
        outbox,
        api,
        databaseHelper,
        userRepository: userRepository,
        attachLifecycle: false,
        attachConnectivity: true,
        connectivityStream: connectivityController.stream,
      );

      addTearDown(() async {
        syncService.dispose();
        outbox.dispose();
        await connectivityController.close();
      });

      // Tạo một mục đang chờ đồng bộ.
      await outbox.enqueue(
        OutboxItem(
          id: 'connectivity-test-1',
          kind: 'writing_attempt',
          payload: {'hanzi': '你', 'mode': 'free', 'score': 95},
        ),
      );

      expect(await outbox.pendingCount(), 1);
      expect(sentPaths, isEmpty);

      // Giả lập thiết bị đang mất mạng.
      connectivityController.add([ConnectivityResult.none]);

      // Đợi listener nhận trạng thái offline.
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Giả lập mạng Wi-Fi được khôi phục.
      connectivityController.add([ConnectivityResult.wifi]);

      // Đợi SyncService tự động flush hàng đợi.
      final deadline = DateTime.now().add(const Duration(seconds: 3));

      while (DateTime.now().isBefore(deadline)) {
        if (sentPaths.isNotEmpty && await outbox.pendingCount() == 0) {
          break;
        }

        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      expect(sentPaths, ['/api/sync/push']);
      expect(await outbox.pendingCount(), 0);
    });

    test('pullAll() gọi GET /sync/pull và cập nhật local_user, local_srs_cards, local_writing_attempts, local_events', () async {
      await storage.saveToken('token');

      final now = DateTime.utc(2026, 11, 30, 7, 0);

      final api = ApiClient(
        baseUrl: 'http://x/api',
        storage: storage,
        client: MockClient((request) async {
          expect(request.url.path, '/api/sync/pull');

          return http.Response(
            jsonEncode({
              'user': {
                'id': 'user-1',
                'email': 'demo@chailish.dev',
                'full_name': 'Demo User',
                'display_name': 'TieuLong',
                'avatar_url': null,
                'level': 'HSK1',
                'daily_goal_minutes': 20,
                'reminder_time': '20:00',
                'xp_total': 125,
                'placement_done': true,
                'created_at': now.toIso8601String(),
              },
              'xp_total': 125,
              'streak': {
                'current_streak': 5,
                'longest_streak': 10,
                'last_active_date': '2026-11-30',
              },
              'srs_cards': [
                {
                  'id': 'srs-1',
                  'word_id': 1,
                  'word_key': 'hsk1-greetings-01/ni-hao',
                  'lesson_code': 'hsk1-greetings-01',
                  'word_code': 'ni-hao',
                  'card_type': 'hanzi_meaning',
                  'ease_factor': 2.5,
                  'interval_days': 6,
                  'repetitions': 2,
                  'lapses': 0,
                  'due_date': '2026-12-06',
                  'last_reviewed_at': now.toIso8601String(),
                  'updated_at': now.toIso8601String(),
                  'synced_at': now.toIso8601String(),
                  'word': {
                    'id': 'ni-hao',
                    'hanzi': '你好',
                    'pinyin': 'nǐ hǎo',
                    'hanViet': 'nhĩ hảo',
                    'meaningVi': 'xin chào',
                  },
                },
              ],
              'writing_attempts': [
                {
                  'id': 'wa-1',
                  'hanzi': '你',
                  'mode': 'free',
                  'wrong_strokes': 1,
                  'hints_used': 0,
                  'score': 90.0,
                  'duration_ms': 2500,
                  'stroke_errors': [
                    {'stroke': 2, 'error': 'wrong_direction'},
                  ],
                  'client_created_at': now.toIso8601String(),
                  'synced_at': now.toIso8601String(),
                },
              ],
              'events': [
                {
                  'id': 'ev-1',
                  'type': 'character_written',
                  'occurred_at': now.toIso8601String(),
                  'synced_at': now.toIso8601String(),
                  'xp': 2,
                  'duration_sec': 30,
                  'score': 90.0,
                  'ref_id': '你',
                  'data': {'mode': 'free'},
                },
              ],
              'synced_at': now.toIso8601String(),
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );

      final outbox = SQLiteOutbox(databaseHelper, api);

      final progress = LocalProgressService(outbox, api, databaseHelper);

      final syncService = SyncService(
        outbox,
        api,
        databaseHelper,
        userRepository: userRepository,
        progressService: progress,
        attachLifecycle: false,
      );

      addTearDown(() {
        syncService.dispose();
        progress.dispose();
        outbox.dispose();
      });

      final result = await syncService.pullAll();

      expect(result, isNotNull);
      expect(result!.xpTotal, 125);
      expect(result.currentStreak, 5);
      expect(result.longestStreak, 10);
      expect(result.srsCardsCount, 1);
      expect(result.writingAttemptsCount, 1);
      expect(result.eventsCount, 1);

      final localUser = await userRepository.getRecord('user-1');

      expect(localUser, isNotNull);
      expect(localUser!.profile.xpTotal, 125);
      expect(localUser.profile.level, 'HSK1');
      expect(localUser.reminderTime, '20:00');

      final cardStore = SqliteSrsCardStore(databaseHelper);
      final card = await cardStore.get('srs-1');

      expect(card, isNotNull);
      expect(card!.word.hanzi, '你好');
      expect(card.repetitions, 2);

      final db = await databaseHelper.database;

      final writingRows = await db.query('local_writing_attempts');

      expect(writingRows, hasLength(1));
      expect(writingRows.first['hanzi'], '你');
      expect(writingRows.first['score'], 90.0);

      final eventRows = await db.query('local_events');

      expect(eventRows, hasLength(1));
      expect(eventRows.first['id'], 'ev-1');
      expect(progress.events, hasLength(1));
    });

    test('pullAll() khi chưa đăng nhập trả về null và không gọi API', () async {
      var called = false;

      final api = ApiClient(
        baseUrl: 'http://x/api',
        storage: storage,
        client: MockClient((_) async {
          called = true;
          return http.Response('{}', 200);
        }),
      );

      final outbox = SQLiteOutbox(databaseHelper, api);

      final syncService = SyncService(
        outbox,
        api,
        databaseHelper,
        userRepository: userRepository,
        attachLifecycle: false,
      );

      addTearDown(() {
        syncService.dispose();
        outbox.dispose();
      });

      final result = await syncService.pullAll();

      expect(result, isNull);
      expect(called, isFalse);
    });

    test(
      'pullAll() không ghi đè thẻ SRS mới hơn đang chờ trong sync_outbox',
      () async {
        await storage.saveToken('token');

        final remoteTime = DateTime.utc(2026, 11, 30, 7, 0);
        final localTime = remoteTime.add(const Duration(minutes: 10));

        const word = Word(
          code: 'ni-hao',
          hanzi: '你好',
          pinyin: 'nǐ hǎo',
          meaningVi: 'xin chào',
          lessonCode: 'hsk1-greetings-01',
        );

        final cardStore = SqliteSrsCardStore(databaseHelper);

        await cardStore.put(
          SrsCard(
            id: 'srs-local',
            word: word,
            cardType: SrsCardType.hanziMeaning,
            easeFactor: 2.6,
            intervalDays: 10,
            repetitions: 3,
            lapses: 0,
            dueAt: localTime.add(const Duration(days: 10)),
            lastReviewedAt: localTime,
            updatedAt: localTime,
          ),
        );

        final db = await databaseHelper.database;

        await db.insert('sync_outbox', {
          'id': 'srs-local',
          'kind': 'srs_card',
          'payload': jsonEncode({'id': 'srs-local'}),
          'created_at': localTime.toIso8601String(),
          'attempts': 0,
        });

        final api = ApiClient(
          baseUrl: 'http://x/api',
          storage: storage,
          client: MockClient((_) async {
            return http.Response(
              jsonEncode({
                'xp_total': 10,
                'streak': {'current_streak': 1, 'longest_streak': 1},
                'srs_cards': [
                  {
                    'id': 'srs-local',
                    'word_id': 1,
                    'word_key': 'hsk1-greetings-01/ni-hao',
                    'lesson_code': 'hsk1-greetings-01',
                    'word_code': 'ni-hao',
                    'card_type': 'hanzi_meaning',
                    'ease_factor': 2.5,
                    'interval_days': 1,
                    'repetitions': 1,
                    'lapses': 0,
                    'due_date': '2026-12-01',
                    'updated_at': remoteTime.toIso8601String(),
                  },
                ],
                'writing_attempts': [],
                'events': [],
              }),
              200,
            );
          }),
        );

        final outbox = SQLiteOutbox(databaseHelper, api);

        final syncService = SyncService(
          outbox,
          api,
          databaseHelper,
          userRepository: userRepository,
          attachLifecycle: false,
        );

        addTearDown(() {
          syncService.dispose();
          outbox.dispose();
        });

        await syncService.pullAll();

        final kept = await cardStore.get('srs-local');

        expect(kept?.repetitions, 3);
        expect(kept?.intervalDays, 10);
      },
    );
  });
}
