import 'dart:io';

import 'package:chailish/core/storage/database_helper.dart';
import 'package:chailish/core/storage/migrations/core_migrations.dart';
import 'package:chailish/core/storage/migrations/database_migration.dart';
import 'package:chailish/core/storage/migrations/migration_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('DatabaseHelper & Migrations', () {
    late DatabaseHelper databaseHelper;

    setUp(() {
      databaseHelper = DatabaseHelper(
        databaseOpener: () => databaseFactory.openDatabase(inMemoryDatabasePath),
      );
    });

    tearDown(() async {
      await databaseHelper.close();
    });

    test('mở được database và tái sử dụng kết nối đang mở', () async {
      final first = await databaseHelper.database;
      final second = await databaseHelper.database;

      expect(first.isOpen, isTrue);
      expect(identical(first, second), isTrue);
    });

    test('nhiều yêu cầu mở đồng thời chỉ mở một kết nối', () async {
      var openCount = 0;
      final concurrentHelper = DatabaseHelper(
        databaseOpener: () async {
          openCount++;
          await Future<void>.delayed(const Duration(milliseconds: 30));
          return databaseFactory.openDatabase(inMemoryDatabasePath);
        },
      );

      try {
        final dbs = await Future.wait([
          concurrentHelper.database,
          concurrentHelper.database,
          concurrentHelper.database,
        ]);

        expect(openCount, 1);
        expect(identical(dbs[0], dbs[1]), isTrue);
        expect(identical(dbs[1], dbs[2]), isTrue);
      } finally {
        await concurrentHelper.close();
      }
    });

    test('có thể đóng database sạch sẽ', () async {
      final db = await databaseHelper.database;
      await databaseHelper.close();
      expect(db.isOpen, isFalse);
    });

    test('tạo đủ 5 bảng lõi với đúng các cột', () async {
      final db = await databaseHelper.database;

      Future<Set<String>> columnsOf(String table) async {
        final tables = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
          [table],
        );
        expect(tables, hasLength(1), reason: 'Thiếu bảng $table');
        final cols = await db.rawQuery('PRAGMA table_info($table)');
        return cols.map((row) => row['name'] as String).toSet();
      }

      expect(
        await columnsOf('sync_outbox'),
        containsAll(['id', 'kind', 'payload', 'created_at', 'attempts']),
      );
      expect(
        await columnsOf('local_events'),
        containsAll([
          'id',
          'type',
          'occurred_at',
          'synced_at',
          'xp',
          'duration_sec',
          'score',
          'ref_id',
          'data',
        ]),
      );
      expect(
        await columnsOf('local_user'),
        containsAll([
          'id',
          'email',
          'full_name',
          'display_name',
          'avatar_url',
          'level',
          'daily_goal_minutes',
          'xp_total',
          'placement_done',
          'reminder_time',
          'scoring_mode',
          'updated_at',
        ]),
      );
      expect(
        await columnsOf('local_srs_cards'),
        containsAll([
          'id',
          'word_key',
          'lesson_code',
          'word_code',
          'card_type',
          'ease_factor',
          'interval_days',
          'repetitions',
          'lapses',
          'due_date',
          'last_reviewed_at',
          'updated_at',
          'word_json',
        ]),
      );
      expect(
        await columnsOf('local_writing_attempts'),
        containsAll([
          'id',
          'hanzi',
          'mode',
          'wrong_strokes',
          'hints_used',
          'score',
          'duration_ms',
          'stroke_errors',
          'created_at',
        ]),
      );
    });

    test('schema_migrations ghi đủ 5 phiên bản và idempotent khi chạy lại', () async {
      final db = await databaseHelper.database;
      await MigrationManager(coreMigrations).migrate(db);

      final rows = await db.query(
        'schema_migrations',
        orderBy: 'version ASC',
      );
      expect(rows.map((r) => r['version']), [1, 2, 3, 4, 5]);
    });

    test('MigrationManager từ chối version trùng hoặc <= 0', () async {
      final db = await databaseFactory.openDatabase(inMemoryDatabasePath);
      addTearDown(db.close);

      await expectLater(
        MigrationManager([
          const _StubMigration(1),
          const _StubMigration(1),
        ]).migrate(db),
        throwsStateError,
      );
      await expectLater(
        MigrationManager([const _StubMigration(0)]).migrate(db),
        throwsStateError,
      );
    });

    test('dữ liệu ghi vào local_writing_attempts tồn tại qua lần mở lại', () async {
      final tempDir = await Directory.systemTemp.createTemp('chailish_db_');
      final dbPath = p.join(tempDir.path, 'writing_test.db');

      final first = DatabaseHelper(
        databaseOpener: () => databaseFactory.openDatabase(dbPath),
      );
      try {
        final db = await first.database;
        await db.insert('local_writing_attempts', {
          'id': 'attempt-1',
          'hanzi': '好',
          'mode': 'free',
          'wrong_strokes': 1,
          'hints_used': 0,
          'score': 88.5,
          'duration_ms': 3200,
          'stroke_errors': '[{"stroke":2,"error":"direction"}]',
          'created_at': DateTime.utc(2026, 11, 25).toIso8601String(),
        });
      } finally {
        await first.close();
      }

      final second = DatabaseHelper(
        databaseOpener: () => databaseFactory.openDatabase(dbPath),
      );
      try {
        final db = await second.database;
        final rows = await db.query('local_writing_attempts');
        expect(rows, hasLength(1));
        expect(rows.first['hanzi'], '好');
        expect(rows.first['score'], 88.5);
      } finally {
        await second.close();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });
  });
}

class _StubMigration implements DatabaseMigration {
  @override
  final int version;

  const _StubMigration(this.version);

  @override
  String get description => 'stub-$version';

  @override
  Future<void> up(DatabaseExecutor db) async {}
}
