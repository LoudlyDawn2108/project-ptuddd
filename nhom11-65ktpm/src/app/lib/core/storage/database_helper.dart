import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

import 'migrations/core_migrations.dart';
import 'migrations/migration_manager.dart';

/// Hàm mở database có thể thay thế khi chạy kiểm thử.
typedef DatabaseOpener = Future<sqflite.Database> Function();

/// Quản lý kết nối SQLite cục bộ và tự động chạy migration khi mở.
class DatabaseHelper {
  /// Hàm mở database tùy chọn, chủ yếu dùng trong kiểm thử.
  final DatabaseOpener? databaseOpener;

  sqflite.Database? _database;
  Future<sqflite.Database>? _opening;

  DatabaseHelper({this.databaseOpener});

  /// Lấy kết nối database. Nếu chưa mở thì mở mới và chạy migration.
  Future<sqflite.Database> get database {
    final current = _database;
    if (current != null && current.isOpen) {
      return Future.value(current);
    }
    return _opening ??= _openDatabase().whenComplete(() {
      _opening = null;
    });
  }

  /// Mở database nếu nền tảng hỗ trợ sqflite; trả về `null` khi chạy trong
  /// widget test trên VM chưa khởi tạo `sqflite_common_ffi`.
  Future<sqflite.Database?> openIfAvailable() async {
    try {
      return await database;
    } on MissingPluginException {
      return null;
    } on StateError catch (e) {
      if (databaseOpener == null &&
          e.message.contains('databaseFactory not initialized')) {
        return null;
      }
      rethrow;
    }
  }

  Future<sqflite.Database> _openDatabase() async {
    final opener = databaseOpener;
    final db = opener != null ? await opener() : await _openDefaultDatabase();

    try {
      final migrationManager = MigrationManager(coreMigrations);
      await migrationManager.migrate(db);
      _database = db;
      return db;
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  Future<sqflite.Database> _openDefaultDatabase() async {
    final directory = await sqflite.getDatabasesPath();
    final databasePath = '$directory/chailish.db';
    return sqflite.openDatabase(databasePath, version: 1);
  }

  /// Đóng kết nối database hiện tại.
  Future<void> close() async {
    final opening = _opening;
    if (opening != null) {
      try {
        await opening;
      } catch (_) {
        // Bỏ qua lỗi khởi tạo để vẫn có thể đóng helper sạch sẽ.
      }
    }

    final db = _database;
    _database = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }
}

/// Provider dùng chung trong ứng dụng.
final databaseProvider = Provider<DatabaseHelper>((ref) {
  final helper = DatabaseHelper();
  ref.onDispose(() {
    unawaited(helper.close());
  });
  return helper;
});
