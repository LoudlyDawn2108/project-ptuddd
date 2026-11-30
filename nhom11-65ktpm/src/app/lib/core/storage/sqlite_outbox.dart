import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

import '../contracts/outbox.dart';
import '../network/api_client.dart';
import 'database_helper.dart';

/// Outbox thật: lưu hàng đợi xuống SQLite để không mất dữ liệu
/// khi người dùng tắt hoặc khởi động lại ứng dụng.
class SQLiteOutbox implements Outbox {
  final DatabaseHelper _databaseHelper;
  final ApiClient _api;

  final StreamController<int> _changes = StreamController<int>.broadcast();
  final List<OutboxItem> _fallbackItems = <OutboxItem>[];

  Future<void>? _running;
  bool _flushRequested = false;
  bool _disposed = false;

  SQLiteOutbox(this._databaseHelper, this._api);

  @override
  Stream<int> get pendingChanges => _changes.stream;

  void _emitCount(int count) {
    if (!_disposed && !_changes.isClosed) {
      _changes.add(count);
    }
  }

  @override
  Future<int> pendingCount() async {
    final db = await _databaseHelper.openIfAvailable();
    if (db == null) {
      return _fallbackItems.length;
    }

    final result = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM sync_outbox',
    );

    return (result.first['total'] as int?) ?? 0;
  }

  @override
  Future<void> enqueue(OutboxItem item) async {
    final db = await _databaseHelper.openIfAvailable();
    if (db == null) {
      _fallbackItems.removeWhere((existing) => existing.id == item.id);
      _fallbackItems.add(item);
      _emitCount(_fallbackItems.length);
      unawaited(flush());
      return;
    }

    await db.insert(
      'sync_outbox',
      {
        'id': item.id,
        'kind': item.kind,
        'payload': jsonEncode(item.payload),
        'created_at': item.createdAt.toUtc().toIso8601String(),
        'attempts': item.attempts,
      },
      conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
    );

    _emitCount(await pendingCount());

    // Lưu thành công rồi mới thử đồng bộ.
    unawaited(flush());
  }

  @override
  Future<void> flush() {
    if (_disposed) return Future<void>.value();
    _flushRequested = true;
    return _running ??= _runFlushLoop().whenComplete(() {
      _running = null;
    });
  }

  Future<void> _runFlushLoop() async {
    while (_flushRequested && !_disposed) {
      _flushRequested = false;
      final shouldContinue = await _flush();
      if (!shouldContinue) break;
    }
  }

  Future<bool> _flush() async {
    final db = await _databaseHelper.openIfAvailable();
    if (db == null) {
      return _flushFallback();
    }

    // Chưa đăng nhập thì giữ nguyên dữ liệu.
    if ((await _api.storage.getToken()) == null) {
      return false;
    }

    // Chỉ xử lý kind event vì API /events đã được xác minh.
    // Các kind khác (srs_card, writing_attempt, pronunciation_attempt)
    // tiếp tục nằm trong hàng đợi cho #25.
    while (!_disposed) {
      final rows = await db.query(
        'sync_outbox',
        where: 'kind = ?',
        whereArgs: ['event'],
        orderBy: 'created_at ASC',
        limit: 200,
      );

      if (rows.isEmpty) {
        return true;
      }

      final ids = <String>[];
      final events = <Map<String, dynamic>>[];

      try {
        for (final row in rows) {
          ids.add(row['id'] as String);
          events.add(
            Map<String, dynamic>.from(
              jsonDecode(row['payload'] as String) as Map,
            ),
          );
        }
      } catch (e) {
        debugPrint('SQLiteOutbox: Dữ liệu Outbox không hợp lệ: $e');
        return false;
      }

      try {
        await _api.post('/events', body: {'events': events});
      } catch (e) {
        await db.transaction((txn) async {
          for (final id in ids) {
            await txn.rawUpdate(
              'UPDATE sync_outbox SET attempts = attempts + 1 WHERE id = ?',
              [id],
            );
          }
        });

        debugPrint(
          'SQLiteOutbox: Chưa gửi được ${ids.length} sự kiện. '
          'Dữ liệu vẫn được giữ lại. Lỗi: $e',
        );
        return false;
      }

      try {
        await db.transaction((txn) async {
          for (final id in ids) {
            await txn.delete('sync_outbox', where: 'id = ?', whereArgs: [id]);
          }
        });

        _emitCount(await pendingCount());
      } catch (e) {
        debugPrint(
          'SQLiteOutbox: API đã nhận dữ liệu nhưng xóa hàng đợi '
          'thất bại. Có thể cần thử lại. Lỗi: $e',
        );
        return false;
      }
    }

    return false;
  }

  Future<bool> _flushFallback() async {
    final events = _fallbackItems.where((i) => i.kind == 'event').toList();
    if (events.isEmpty) return true;
    if ((await _api.storage.getToken()) == null) return false;
    try {
      for (var i = 0; i < events.length; i += 200) {
        final batch = events.skip(i).take(200).toList();
        await _api.post(
          '/events',
          body: {
            'events': [for (final e in batch) e.payload],
          },
        );
        _fallbackItems.removeWhere(batch.contains);
        _emitCount(_fallbackItems.length);
      }
      return true;
    } catch (e) {
      for (final item in events) {
        item.attempts++;
      }
      debugPrint(
        'SQLiteOutbox: Chưa gửi được ${events.length} sự kiện, sẽ thử lại ($e)',
      );
      return false;
    }
  }

  /// Đóng stream khi provider bị hủy.
  void dispose() {
    _disposed = true;
    unawaited(_changes.close());
  }
}
