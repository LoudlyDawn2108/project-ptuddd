import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

import '../contracts/outbox.dart';
import '../network/api_client.dart';
import 'database_helper.dart';

typedef BackoffCalculator = Duration Function(int attempts);
typedef OutboxClock = DateTime Function();

/// Outbox thật: lưu hàng đợi xuống SQLite để không mất dữ liệu
/// khi người dùng tắt hoặc khởi động lại ứng dụng.
class SQLiteOutbox implements Outbox {
  static const int maxBatchSize = 200;
  static const Duration maxBackoff = Duration(minutes: 5);

  /// Tính thời gian chờ retry mặc định: 2s, 4s, 8s... tối đa 5 phút.
  static Duration defaultBackoff(int attempts) {
    if (attempts <= 0) return Duration.zero;
    final exponent = (attempts - 1).clamp(0, 10);
    final duration = Duration(seconds: 2 * (1 << exponent));
    return duration > maxBackoff ? maxBackoff : duration;
  }

  final DatabaseHelper _databaseHelper;
  final ApiClient _api;
  final BackoffCalculator _backoffCalculator;
  final OutboxClock _clock;

  final StreamController<int> _changes = StreamController<int>.broadcast();
  final List<OutboxItem> _fallbackItems = <OutboxItem>[];
  final Map<String, DateTime> _nextRetryById = <String, DateTime>{};

  /// Mục bị server từ chối (4xx) hoặc hỏng dữ liệu: vẫn chờ hết giờ thử lại dù mạng đã có.
  final Set<String> _rejectedIds = <String>{};

  Future<void>? _running;
  Timer? _retryTimer;
  bool _flushRequested = false;
  bool _ignoreBackoffRequested = false;
  bool _disposed = false;

  SQLiteOutbox(
    this._databaseHelper,
    this._api, {
    BackoffCalculator? backoffCalculator,
    OutboxClock? clock,
  }) : _backoffCalculator = backoffCalculator ?? defaultBackoff,
       _clock = clock ?? DateTime.now;

  @override
  Stream<int> get pendingChanges => _changes.stream;

  @visibleForTesting
  DateTime? nextRetryAtFor(String id) => _nextRetryById[id];

  /// Xoá trạng thái chờ backoff (vd. khi mạng vừa khôi phục).
  void resetBackoff() {
    _nextRetryById.clear();
    _rejectedIds.clear();
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  /// Bảng `sync_outbox` vừa bị xoá (đăng xuất / đổi tài khoản).
  void onCleared() {
    resetBackoff();
    _fallbackItems.clear();
    _emitCount(0);
  }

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
    _nextRetryById.remove(item.id);
    _rejectedIds.remove(item.id);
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
  Future<void> flush({bool ignoreBackoff = false}) {
    if (_disposed) return Future<void>.value();
    if (ignoreBackoff) {
      resetBackoff();
      _ignoreBackoffRequested = true;
    }
    _flushRequested = true;
    return _running ??= _runFlushLoop().whenComplete(() {
      _running = null;
    });
  }

  Future<void> _runFlushLoop() async {
    while (_flushRequested && !_disposed) {
      _flushRequested = false;
      final ignoreBackoff = _ignoreBackoffRequested;
      _ignoreBackoffRequested = false;
      final shouldContinue = await _flush(ignoreBackoff: ignoreBackoff);
      if (!shouldContinue) _flushRequested = false;
      await _armRetryTimer();
    }
  }

  /// Hẹn lần gửi tới theo mục đến hạn sớm nhất còn trong hàng đợi. Phải tính lại sau mỗi
  /// lượt: mỗi lần thất bại chỉ biết giờ của mục vừa lỗi, có thể đã ghi đè hẹn của mục khác.
  Future<void> _armRetryTimer() async {
    if (_nextRetryById.isEmpty || _disposed) return;
    if ((await _api.storage.getToken()) == null) return;
    final db = await _databaseHelper.openIfAvailable();
    final ids = db == null
        ? _fallbackItems.map((i) => i.id).toSet()
        : (await db.query('sync_outbox', columns: ['id'])).map((r) => r['id'] as String).toSet();
    _nextRetryById.removeWhere((id, _) => !ids.contains(id));
    _rejectedIds.removeWhere((id) => !ids.contains(id));
    if (_nextRetryById.isEmpty) return;
    final earliest = _nextRetryById.values.reduce((a, b) => a.isBefore(b) ? a : b);
    final delay = earliest.difference(_clock());
    _scheduleRetry(delay < const Duration(seconds: 1) ? const Duration(seconds: 1) : delay);
  }

  /// Vừa gửi thành công nghĩa là server đã sống lại: các mục đang chờ vì lỗi kết nối
  /// được gửi ngay, không đợi hết giờ thử lại (có thể tới 5 phút).
  void _onServerReachable(Iterable<String> sentIds) {
    for (final id in sentIds) {
      _nextRetryById.remove(id);
      _rejectedIds.remove(id);
    }
    final waiting = _nextRetryById.length;
    _nextRetryById.removeWhere((id, _) => !_rejectedIds.contains(id));
    if (_nextRetryById.length != waiting) _flushRequested = true;
  }

  Future<bool> _flush({required bool ignoreBackoff}) async {
    final db = await _databaseHelper.openIfAvailable();
    if (db == null) {
      return _flushFallback(ignoreBackoff: ignoreBackoff);
    }

    // Chưa đăng nhập (mode bỏ qua login) thì giữ nguyên dữ liệu không báo lỗi.
    if ((await _api.storage.getToken()) == null) {
      return false;
    }

    final kindRows = await db.rawQuery(
      "SELECT DISTINCT kind FROM sync_outbox "
      "ORDER BY CASE WHEN kind = 'event' THEN 0 ELSE 1 END, kind ASC",
    );
    if (kindRows.isEmpty) {
      return true;
    }

    for (final kindRow in kindRows) {
      if (_disposed) return false;
      final kind = kindRow['kind'] as String;
      final ok = await _flushKind(
        db,
        kind,
        ignoreBackoff: ignoreBackoff,
      );
      if (!ok) return false;
    }

    return true;
  }

  Future<bool> _flushKind(
    sqflite.Database db,
    String kind, {
    required bool ignoreBackoff,
  }) async {
    while (!_disposed) {
      final rows = await db.query(
        'sync_outbox',
        where: 'kind = ?',
        whereArgs: [kind],
        orderBy: 'created_at ASC',
      );
      if (rows.isEmpty) return true;

      final now = _clock();
      final readyRows = <Map<String, Object?>>[];
      for (final row in rows) {
        final id = row['id'] as String;
        final retryAt = _nextRetryById[id];
        if (!ignoreBackoff && retryAt != null && now.isBefore(retryAt)) {
          continue;
        }
        readyRows.add(row);
        if (readyRows.length >= maxBatchSize) break;
      }

      if (readyRows.isEmpty) {
        // Các mục còn lại của kind này đang chờ hết thời gian backoff.
        return true;
      }

      final ids = <String>[];
      final payloads = <Map<String, dynamic>>[];

      try {
        for (final row in readyRows) {
          ids.add(row['id'] as String);
          payloads.add(
            Map<String, dynamic>.from(
              jsonDecode(row['payload'] as String) as Map,
            ),
          );
        }
      } catch (e) {
        debugPrint('SQLiteOutbox: Dữ liệu Outbox không hợp lệ ($kind): $e');
        await _recordFailures(db, readyRows, rejected: true);
        return false;
      }

      try {
        await _sendBatch(kind, ids, payloads);
      } catch (e) {
        await _recordFailures(db, readyRows, rejected: !_shouldStopFlushingAfterError(e));
        debugPrint(
          'SQLiteOutbox: Chưa gửi được ${ids.length} mục ($kind). '
          'Dữ liệu vẫn được giữ lại. Lỗi: $e',
        );
        if (_shouldStopFlushingAfterError(e)) {
          return false;
        }
        // Lỗi dữ liệu 4xx của kind này không chặn các kind khác tiếp tục đẩy.
        return true;
      }

      try {
        await db.transaction((txn) async {
          for (final id in ids) {
            await txn.delete('sync_outbox', where: 'id = ?', whereArgs: [id]);
          }
        });
        _onServerReachable(ids);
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

  Future<void> _sendBatch(
    String kind,
    List<String> ids,
    List<Map<String, dynamic>> payloads,
  ) async {
    if (kind == 'event') {
      await _api.post('/events', body: {'events': payloads});
      return;
    }
    final items = <Map<String, dynamic>>[
      for (var i = 0; i < ids.length; i++)
        {
          'id': ids[i],
          'kind': kind,
          'payload': payloads[i],
        },
    ];
    await _api.post('/sync/push', body: {'items': items});
  }

  Future<void> _recordFailures(
    sqflite.Database db,
    List<Map<String, Object?>> failedRows, {
    required bool rejected,
  }) async {
    final now = _clock();

    await db.transaction((txn) async {
      for (final row in failedRows) {
        final id = row['id'] as String;
        final nextAttempts = ((row['attempts'] as num?)?.toInt() ?? 0) + 1;
        await txn.rawUpdate(
          'UPDATE sync_outbox SET attempts = ? WHERE id = ?',
          [nextAttempts, id],
        );
        _nextRetryById[id] = now.add(_backoffCalculator(nextAttempts));
        rejected ? _rejectedIds.add(id) : _rejectedIds.remove(id);
      }
    });
  }

  Future<bool> _flushFallback({required bool ignoreBackoff}) async {
    if (_fallbackItems.isEmpty) return true;
    if ((await _api.storage.getToken()) == null) return false;

    final kinds = _fallbackItems.map((i) => i.kind).toSet().toList()
      ..sort((a, b) {
        if (a == 'event' && b != 'event') return -1;
        if (b == 'event' && a != 'event') return 1;
        return a.compareTo(b);
      });

    for (final kind in kinds) {
      while (!_disposed) {
        final now = _clock();
        final ready = _fallbackItems
            .where((item) {
              if (item.kind != kind) return false;
              final retryAt = _nextRetryById[item.id];
              return ignoreBackoff || retryAt == null || !now.isBefore(retryAt);
            })
            .take(maxBatchSize)
            .toList();

        if (ready.isEmpty) break;

        try {
          await _sendBatch(
            kind,
            [for (final item in ready) item.id],
            [for (final item in ready) item.payload],
          );
          ready.forEach(_fallbackItems.remove);
          _onServerReachable([for (final item in ready) item.id]);
          _emitCount(_fallbackItems.length);
        } catch (e) {
          final rejected = !_shouldStopFlushingAfterError(e);
          for (final item in ready) {
            item.attempts++;
            _nextRetryById[item.id] = now.add(_backoffCalculator(item.attempts));
            rejected ? _rejectedIds.add(item.id) : _rejectedIds.remove(item.id);
          }
          debugPrint(
            'SQLiteOutbox: Chưa gửi được ${ready.length} mục ($kind), sẽ thử lại ($e)',
          );
          if (_shouldStopFlushingAfterError(e)) {
            return false;
          }
          break;
        }
      }
    }
    return true;
  }

  bool _shouldStopFlushingAfterError(Object error) {
    if (error is ApiException) {
      final code = error.statusCode;
      if (code >= 400 && code < 500 && code != 401 && code != 429) {
        return false;
      }
    }
    return true;
  }

  void _scheduleRetry(Duration delay) {
    _retryTimer?.cancel();
    _retryTimer = null;
    if (_disposed) return;
    _retryTimer = Timer(delay, () {
      if (!_disposed) {
        unawaited(flush());
      }
    });
  }

  /// Đóng stream và huỷ bộ đếm retry khi provider bị hủy.
  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    unawaited(_changes.close());
  }
}
