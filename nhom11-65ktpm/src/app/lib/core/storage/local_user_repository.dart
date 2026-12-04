import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

import '../contracts/models/user_profile.dart';
import 'database_helper.dart';

/// Bản ghi cache cục bộ cho người dùng trong bảng `local_user`.
class LocalUserRecord {
  final UserProfile profile;
  final String? reminderTime;
  final String? scoringMode;
  final DateTime updatedAt;

  const LocalUserRecord({
    required this.profile,
    this.reminderTime,
    this.scoringMode,
    required this.updatedAt,
  });
}

/// Repository lưu/đọc cache hồ sơ người dùng và tuỳ chọn cục bộ trong `local_user`.
class LocalUserRepository {
  final DatabaseHelper _databaseHelper;
  final _fallback = <String, LocalUserRecord>{};

  LocalUserRepository(this._databaseHelper);

  /// Lưu (hoặc cập nhật) hồ sơ người dùng vào `local_user`.
  /// Nếu không truyền [reminderTime] / [scoringMode], giữ nguyên giá trị cũ nếu đã có.
  Future<void> saveProfile(
    UserProfile profile, {
    String? reminderTime,
    bool clearReminderTime = false,
    String? scoringMode,
    bool clearScoringMode = false,
  }) async {
    final now = DateTime.now().toUtc();
    final db = await _databaseHelper.openIfAvailable();

    if (db == null) {
      final existing = _fallback[profile.id];

      _fallback[profile.id] = LocalUserRecord(
        profile: profile,
        reminderTime: clearReminderTime
            ? null
            : (reminderTime ?? profile.reminderTime ?? existing?.reminderTime),
        scoringMode: clearScoringMode
            ? null
            : (scoringMode ?? existing?.scoringMode),
        updatedAt: now,
      );
      return;
    }

    await db.transaction((txn) async {
      final existingRows = await txn.query(
        'local_user',
        columns: ['reminder_time', 'scoring_mode'],
        where: 'id = ?',
        whereArgs: [profile.id],
        limit: 1,
      );

      final existingReminder = existingRows.isEmpty
          ? null
          : existingRows.first['reminder_time'] as String?;

      final existingScoringMode = existingRows.isEmpty
          ? null
          : existingRows.first['scoring_mode'] as String?;

      await txn.insert('local_user', {
        'id': profile.id,
        'email': profile.email,
        'full_name': profile.fullName,
        'display_name': profile.displayName,
        'avatar_url': profile.avatarUrl,
        'level': profile.level,
        'daily_goal_minutes': profile.dailyGoalMinutes,
        'xp_total': profile.xpTotal,
        'placement_done': profile.placementDone ? 1 : 0,
        'reminder_time': clearReminderTime
            ? null
            : (reminderTime ?? profile.reminderTime ?? existingReminder),
        'scoring_mode': clearScoringMode
            ? null
            : (scoringMode ?? existingScoringMode),
        'updated_at': now.toIso8601String(),
      }, conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
    });
  }

  /// Đọc bản ghi đầy đủ từ `local_user` theo [userId] hoặc bản ghi mới nhất.
  Future<LocalUserRecord?> getRecord([String? userId]) async {
    final db = await _databaseHelper.openIfAvailable();

    if (db == null) {
      if (userId != null) return _fallback[userId];
      if (_fallback.isEmpty) return null;

      final records = _fallback.values.toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

      return records.first;
    }

    final rows = userId != null
        ? await db.query(
            'local_user',
            where: 'id = ?',
            whereArgs: [userId],
            limit: 1,
          )
        : await db.query('local_user', orderBy: 'updated_at DESC', limit: 1);

    if (rows.isEmpty) return null;

    return _recordFromRow(rows.first);
  }

  /// Đọc `UserProfile` đã cache theo [userId] hoặc người dùng mới nhất.
  Future<UserProfile?> getProfile([String? userId]) async =>
      (await getRecord(userId))?.profile;

  /// Cập nhật `reminder_time` và/hoặc `scoring_mode` cho người dùng đã cache.
  Future<void> updateSettings({
    String? userId,
    String? reminderTime,
    bool clearReminderTime = false,
    String? scoringMode,
    bool clearScoringMode = false,
  }) async {
    final existing = await getRecord(userId);

    if (existing == null) return;

    await saveProfile(
      existing.profile,
      reminderTime: reminderTime,
      clearReminderTime: clearReminderTime,
      scoringMode: scoringMode,
      clearScoringMode: clearScoringMode,
    );
  }

  /// Xoá cache của một người dùng.
  Future<void> deleteProfile(String userId) async {
    final db = await _databaseHelper.openIfAvailable();

    if (db == null) {
      _fallback.remove(userId);
      return;
    }

    await db.delete('local_user', where: 'id = ?', whereArgs: [userId]);
  }

  /// Xoá toàn bộ cache trong `local_user`.
  Future<void> clear() async {
    final db = await _databaseHelper.openIfAvailable();

    if (db == null) {
      _fallback.clear();
      return;
    }

    await db.delete('local_user');
  }

  LocalUserRecord _recordFromRow(Map<String, Object?> row) {
    final profile = UserProfile(
      id: row['id'] as String,
      email: row['email'] as String,
      fullName: row['full_name'] as String,
      displayName: row['display_name'] as String?,
      avatarUrl: row['avatar_url'] as String?,
      level: row['level'] as String? ?? 'beginner',
      dailyGoalMinutes: (row['daily_goal_minutes'] as num?)?.toInt() ?? 15,
      reminderTime: row['reminder_time'] as String?,
      xpTotal: (row['xp_total'] as num?)?.toInt() ?? 0,
      placementDone: ((row['placement_done'] as num?)?.toInt() ?? 0) != 0,
    );

    return LocalUserRecord(
      profile: profile,
      reminderTime: row['reminder_time'] as String?,
      scoringMode: row['scoring_mode'] as String?,
      updatedAt: DateTime.parse(row['updated_at'] as String).toLocal(),
    );
  }
}

final localUserRepositoryProvider = Provider<LocalUserRepository>(
  (ref) => LocalUserRepository(ref.watch(databaseProvider)),
);
