import 'package:sqflite/sqflite.dart' as sqflite;

import 'database_migration.dart';

/// Tạo bảng lưu lịch sử luyện viết chữ Hán trên thiết bị.
class CreateLocalWritingAttemptsMigration implements DatabaseMigration {
  @override
  int get version => 5;

  @override
  String get description => 'Create local_writing_attempts table';

  @override
  Future<void> up(sqflite.DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS local_writing_attempts (
        id TEXT PRIMARY KEY,
        hanzi TEXT NOT NULL,
        mode TEXT NOT NULL,
        wrong_strokes INTEGER NOT NULL DEFAULT 0,
        hints_used INTEGER NOT NULL DEFAULT 0,
        score REAL NOT NULL,
        duration_ms INTEGER,
        stroke_errors TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_local_writing_attempts_created_at
      ON local_writing_attempts(created_at)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_local_writing_attempts_hanzi
      ON local_writing_attempts(hanzi)
    ''');
  }
}
