import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

import '../contracts/models/learning_event.dart';
import '../contracts/models/user_profile.dart';
import '../contracts/outbox.dart';
import '../contracts/progress_service.dart';
import '../network/api_client.dart';
import 'database_helper.dart';
import 'local_user_repository.dart';
import 'sqlite_outbox.dart';

/// Kết quả trả về sau khi đồng bộ dữ liệu từ server về thiết bị.
class SyncPullResult {
  final int xpTotal;
  final int currentStreak;
  final int longestStreak;
  final int srsCardsCount;
  final int writingAttemptsCount;
  final int eventsCount;
  final DateTime? syncedAt;

  const SyncPullResult({
    required this.xpTotal,
    required this.currentStreak,
    required this.longestStreak,
    required this.srsCardsCount,
    required this.writingAttemptsCount,
    required this.eventsCount,
    this.syncedAt,
  });
}

/// Điều phối đồng bộ offline-first.
class SyncService {
  final Outbox _outbox;
  final ApiClient _api;
  final DatabaseHelper _databaseHelper;
  final LocalUserRepository _userRepository;
  final ProgressService? _progressService;

  AppLifecycleListener? _lifecycleListener;

  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  Future<SyncPullResult?>? _pullInFlight;

  bool _disposed = false;
  bool? _wasConnected;

  SyncService(
    this._outbox,
    this._api,
    this._databaseHelper, {
    LocalUserRepository? userRepository,
    this._progressService,
    bool attachLifecycle = true,
    bool attachConnectivity = false,
    Stream<List<ConnectivityResult>>? connectivityStream,
  }) : _userRepository =
           userRepository ?? LocalUserRepository(_databaseHelper) {
    if (attachLifecycle) {
      try {
        _lifecycleListener = AppLifecycleListener(onResume: _onAppResumed);
      } catch (_) {
        // Bỏ qua nếu test Dart thuần chưa khởi tạo WidgetsBinding.
      }
    }

    if (attachConnectivity) {
      final stream = connectivityStream ?? Connectivity().onConnectivityChanged;

      _connectivitySubscription = stream.listen(
        _onConnectivityChanged,
        onError: (Object error, StackTrace stackTrace) {
          // Lỗi theo dõi mạng không được làm ứng dụng bị dừng.
        },
      );
    }
  }

  /// Được gọi khi ứng dụng quay lại foreground.
  void _onAppResumed() {
    if (_disposed) return;

    unawaited(triggerFlush());
  }

  /// Xử lý thay đổi trạng thái kết nối mạng.
  void _onConnectivityChanged(List<ConnectivityResult> results) {
    if (_disposed) return;

    final isConnected = results.any(
      (result) => result != ConnectivityResult.none,
    );

    final wasConnected = _wasConnected;
    _wasConnected = isConnected;

    // Đồng bộ khi lần đầu phát hiện có mạng
    // hoặc khi chuyển từ mất mạng sang có mạng.
    if (isConnected && (wasConnected == null || !wasConnected)) {
      unawaited(_flushAfterNetworkRestored());
    }
  }

  /// Thực hiện đồng bộ khi mạng được khôi phục.
  Future<void> _flushAfterNetworkRestored() async {
    try {
      await onNetworkRestored();
    } catch (error, stackTrace) {
      debugPrint(
        'SyncService: Không thể đồng bộ khi mạng được khôi phục: $error',
      );
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  /// Kích hoạt đẩy hàng đợi đồng bộ.
  Future<void> triggerFlush({bool force = false}) async {
    if (_disposed) return;

    final outbox = _outbox;

    if (force && outbox is SQLiteOutbox) {
      await outbox.flush(ignoreBackoff: true);
      return;
    }

    await outbox.flush();
  }

  /// Gọi khi phát hiện kết nối mạng được khôi phục.
  Future<void> onNetworkRestored() {
    return triggerFlush(force: true);
  }

  /// Kéo dữ liệu người dùng từ GET /sync/pull
  /// và cập nhật SQLite.
  ///
  /// Trả về null nếu người dùng chưa đăng nhập.
  Future<SyncPullResult?> pullAll({DateTime? since}) {
    if (_disposed) {
      return Future<SyncPullResult?>.value(null);
    }

    if (since != null) {
      return _pullAll(since: since);
    }

    return _pullInFlight ??= _pullAll().whenComplete(() {
      _pullInFlight = null;
    });
  }

  Future<SyncPullResult?> _pullAll({DateTime? since}) async {
    final token = await _api.storage.getToken();

    if (token == null || token.isEmpty) {
      return null;
    }

    final endpoint = since == null
        ? '/sync/pull'
        : '/sync/pull?${Uri(queryParameters: {'since': since.toUtc().toIso8601String()}).query}';

    final raw = await _api.get(endpoint);

    if (raw is! Map<String, dynamic>) {
      throw const FormatException('Phản hồi /sync/pull không hợp lệ.');
    }

    final xpTotal = (raw['xp_total'] as num?)?.toInt() ?? 0;

    final streakMap = raw['streak'] is Map
        ? Map<String, dynamic>.from(raw['streak'] as Map)
        : const <String, dynamic>{};

    final currentStreak = (streakMap['current_streak'] as num?)?.toInt() ?? 0;

    final longestStreak = (streakMap['longest_streak'] as num?)?.toInt() ?? 0;

    final syncedAtRaw = raw['synced_at'] as String?;

    final syncedAt = syncedAtRaw == null
        ? null
        : DateTime.tryParse(syncedAtRaw)?.toLocal();

    await _updateLocalUser(raw, xpTotal);

    final rawCards = raw['srs_cards'] as List? ?? const [];
    final rawWritings = raw['writing_attempts'] as List? ?? const [];
    final rawEvents = raw['events'] as List? ?? const [];

    final pulledEvents = <LearningEvent>[
      for (final item in rawEvents)
        LearningEvent.fromJson(Map<String, dynamic>.from(item as Map)),
    ];

    final db = await _databaseHelper.openIfAvailable();

    if (db != null) {
      await db.transaction((txn) async {
        await _upsertSrsCards(txn, rawCards);
        await _upsertWritingAttempts(txn, rawWritings);
        await _upsertEvents(txn, pulledEvents);
      });
    }

    final progress = _progressService;

    if (progress != null && pulledEvents.isNotEmpty) {
      await progress.addAll(pulledEvents, sync: false);
    }

    return SyncPullResult(
      xpTotal: xpTotal,
      currentStreak: currentStreak,
      longestStreak: longestStreak,
      srsCardsCount: rawCards.length,
      writingAttemptsCount: rawWritings.length,
      eventsCount: pulledEvents.length,
      syncedAt: syncedAt,
    );
  }

  Future<void> _updateLocalUser(Map<String, dynamic> raw, int xpTotal) async {
    final userRaw = raw['user'];

    if (userRaw is Map) {
      final userMap = Map<String, dynamic>.from(userRaw);

      userMap['xp_total'] ??= xpTotal;

      final profile = UserProfile.fromJson(userMap);

      await _userRepository.saveProfile(
        profile,
        reminderTime: profile.reminderTime,
      );

      return;
    }

    final existing = await _userRepository.getRecord();

    if (existing != null) {
      final p = existing.profile;

      await _userRepository.saveProfile(
        UserProfile(
          id: p.id,
          email: p.email,
          fullName: p.fullName,
          displayName: p.displayName,
          avatarUrl: p.avatarUrl,
          level: p.level,
          dailyGoalMinutes: p.dailyGoalMinutes,
          reminderTime: p.reminderTime,
          xpTotal: xpTotal,
          placementDone: p.placementDone,
        ),
        reminderTime: existing.reminderTime,
      );
    }
  }

  Future<void> _upsertSrsCards(
    sqflite.Transaction txn,
    List<dynamic> rawCards,
  ) async {
    if (rawCards.isEmpty) return;

    final pendingRows = await txn.query(
      'sync_outbox',
      columns: ['id'],
      where: 'kind = ?',
      whereArgs: ['srs_card'],
    );

    final pendingIds = pendingRows.map((row) => row['id'] as String).toSet();

    for (final item in rawCards) {
      final cardMap = Map<String, dynamic>.from(item as Map);

      final id = cardMap['id'] as String;
      final rawKey = cardMap['word_key'] as String?;

      final parts = rawKey != null && rawKey.contains('/')
          ? rawKey.split('/')
          : const <String>[];

      final lessonCode =
          cardMap['lesson_code'] as String? ??
          (parts.length >= 2 ? parts.first : '');

      final wordCode =
          cardMap['word_code'] as String? ??
          (parts.length >= 2 ? parts.sublist(1).join('/') : '');

      final wordKey = rawKey ?? '$lessonCode/$wordCode';
      final cardType = cardMap['card_type'] as String;

      final updatedAtRaw = cardMap['updated_at'] as String?;

      final remoteUpdatedAt = updatedAtRaw == null
          ? DateTime.now().toUtc()
          : DateTime.parse(updatedAtRaw).toUtc();

      // Không ghi đè dữ liệu local mới hơn đang chờ đồng bộ.
      if (pendingIds.contains(id)) {
        final localRows = await txn.query(
          'local_srs_cards',
          columns: ['updated_at'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );

        if (localRows.isNotEmpty) {
          final localUpdatedRaw = localRows.first['updated_at'] as String?;

          final localUpdated = localUpdatedRaw == null
              ? null
              : DateTime.tryParse(localUpdatedRaw)?.toUtc();

          if (localUpdated != null && localUpdated.isAfter(remoteUpdatedAt)) {
            continue;
          }
        }
      }

      final wordRaw = cardMap['word'];

      final wordJson = wordRaw is Map
          ? Map<String, dynamic>.from(wordRaw)
          : <String, dynamic>{
              'id': wordCode,
              'hanzi': cardMap['hanzi'] as String? ?? wordCode,
              'pinyin': cardMap['pinyin'] as String? ?? '',
              'meaningVi': cardMap['meaning_vi'] as String? ?? '',
            };

      wordJson.putIfAbsent('id', () => wordCode);

      final lastReviewedRaw = cardMap['last_reviewed_at'] as String?;

      await txn.insert('local_srs_cards', {
        'id': id,
        'word_key': wordKey,
        'lesson_code': lessonCode,
        'word_code': wordCode,
        'card_type': cardType,
        'ease_factor': (cardMap['ease_factor'] as num?)?.toDouble() ?? 2.5,
        'interval_days': (cardMap['interval_days'] as num?)?.toInt() ?? 0,
        'repetitions': (cardMap['repetitions'] as num?)?.toInt() ?? 0,
        'lapses': (cardMap['lapses'] as num?)?.toInt() ?? 0,
        'due_date': cardMap['due_date'] as String,
        'last_reviewed_at': lastReviewedRaw == null
            ? null
            : DateTime.parse(lastReviewedRaw).toUtc().toIso8601String(),
        'updated_at': remoteUpdatedAt.toIso8601String(),
        'word_json': jsonEncode(wordJson),
      }, conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
    }
  }

  Future<void> _upsertWritingAttempts(
    sqflite.Transaction txn,
    List<dynamic> rawWritings,
  ) async {
    for (final item in rawWritings) {
      final w = Map<String, dynamic>.from(item as Map);

      final createdRaw =
          (w['client_created_at'] ?? w['created_at'] ?? w['synced_at'])
              as String?;

      final createdAt = createdRaw == null
          ? DateTime.now().toUtc().toIso8601String()
          : DateTime.parse(createdRaw).toUtc().toIso8601String();

      final strokeErrors = w['stroke_errors'];

      await txn.insert('local_writing_attempts', {
        'id': w['id'] as String,
        'hanzi': w['hanzi'] as String,
        'mode': w['mode'] as String,
        'wrong_strokes': (w['wrong_strokes'] as num?)?.toInt() ?? 0,
        'hints_used': (w['hints_used'] as num?)?.toInt() ?? 0,
        'score': (w['score'] as num).toDouble(),
        'duration_ms': (w['duration_ms'] as num?)?.toInt(),
        'stroke_errors': strokeErrors == null ? null : jsonEncode(strokeErrors),
        'created_at': createdAt,
      }, conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
    }
  }

  Future<void> _upsertEvents(
    sqflite.Transaction txn,
    List<LearningEvent> events,
  ) async {
    for (final event in events) {
      await txn.insert('local_events', {
        'id': event.id,
        'type': event.type.wire,
        'occurred_at': event.occurredAt.toUtc().toIso8601String(),
        'synced_at': event.syncedAt?.toUtc().toIso8601String(),
        'xp': event.xp,
        'duration_sec': event.durationSec,
        'score': event.score,
        'ref_id': event.refId,
        'data': event.data == null ? null : jsonEncode(event.data),
      }, conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
    }
  }

  /// Giải phóng các listener khi service không còn được sử dụng.
  void dispose() {
    _disposed = true;

    _lifecycleListener?.dispose();
    _lifecycleListener = null;

    final subscription = _connectivitySubscription;
    _connectivitySubscription = null;

    if (subscription != null) {
      unawaited(subscription.cancel());
    }
  }
}

final syncServiceProvider = Provider<SyncService>((ref) {
  final db = ref.watch(databaseProvider);

  final service = SyncService(
    ref.watch(outboxProvider),
    ref.watch(apiClientProvider),
    db,
    userRepository: ref.watch(localUserRepositoryProvider),
    progressService: ref.watch(progressServiceProvider),
    attachLifecycle: true,
    attachConnectivity: true,
  );

  ref.onDispose(service.dispose);

  // Thử đồng bộ khi service được khởi tạo.
  // Nếu chưa đăng nhập hoặc API lỗi, dữ liệu vẫn được giữ trong Outbox.
  unawaited(service.triggerFlush());

  return service;
});
