import 'package:sqflite/sqflite.dart' as sqflite;

import 'database_migration.dart';

/// Tạo bảng cache thông tin người dùng (`UserProfile` + `reminder_time` + `scoring_mode`).
class CreateLocalUserMigration implements DatabaseMigration {
  @override
  int get version => 3;

  @override
  String get description => 'Create local_user table';

  @override
  Future<void> up(sqflite.DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS local_user (
        id TEXT PRIMARY KEY,
        email TEXT NOT NULL,
        full_name TEXT NOT NULL,
        display_name TEXT,
        avatar_url TEXT,
        level TEXT NOT NULL DEFAULT 'beginner',
        daily_goal_minutes INTEGER NOT NULL DEFAULT 15,
        xp_total INTEGER NOT NULL DEFAULT 0,
        placement_done INTEGER NOT NULL DEFAULT 0,
        reminder_time TEXT,
        scoring_mode TEXT,
        updated_at TEXT NOT NULL
      )
    ''');
  }
}
