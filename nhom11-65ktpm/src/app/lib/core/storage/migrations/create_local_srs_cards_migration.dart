import 'package:sqflite/sqflite.dart' as sqflite;

import 'database_migration.dart';

/// Tạo bảng lưu thẻ ôn tập SM-2 trên thiết bị, khớp với `SrsCard`.
class CreateLocalSrsCardsMigration implements DatabaseMigration {
  @override
  int get version => 4;

  @override
  String get description => 'Create local_srs_cards table';

  @override
  Future<void> up(sqflite.DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS local_srs_cards (
        id TEXT PRIMARY KEY,
        word_key TEXT NOT NULL,
        lesson_code TEXT NOT NULL,
        word_code TEXT NOT NULL,
        card_type TEXT NOT NULL,
        ease_factor REAL NOT NULL,
        interval_days INTEGER NOT NULL,
        repetitions INTEGER NOT NULL,
        lapses INTEGER NOT NULL,
        due_date TEXT NOT NULL,
        last_reviewed_at TEXT,
        updated_at TEXT NOT NULL,
        word_json TEXT NOT NULL,
        UNIQUE(word_key, card_type)
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_local_srs_cards_due_date
      ON local_srs_cards(due_date)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_local_srs_cards_word_type
      ON local_srs_cards(word_key, card_type)
    ''');
  }
}
