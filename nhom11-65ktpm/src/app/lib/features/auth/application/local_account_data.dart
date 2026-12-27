import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/contracts/contracts.dart';
import '../../../core/storage/database_helper.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../../../core/storage/sqlite_outbox.dart';
import '../../flashcard/data/local_srs_service.dart';

/// Dữ liệu học trên máy (sự kiện, thẻ ôn, bài viết, hàng đợi gửi) thuộc về MỘT tài khoản.
///
/// - Khách học trước rồi mới đăng nhập: dữ liệu được nhập vào tài khoản đó.
/// - Đăng xuất: gửi nốt rồi xoá khỏi máy ([flushPending], [clear]).
/// - Đăng nhập tài khoản khác: xoá dữ liệu của người trước ([switchTo]), không trộn hai người.
/// - Đăng nhập xong: lấy lại tiến độ và thẻ ôn từ server ([restore]).
class LocalAccountData {
  LocalAccountData(this._ref);

  final Ref _ref;

  static const _userTables = [
    'sync_outbox',
    'local_events',
    'local_srs_cards',
    'local_writing_attempts',
    'local_user',
  ];

  SecureStorageService get _storage => _ref.read(secureStorageProvider);

  /// Gửi những gì đang chờ, trả về số mục chưa gửi được (mất mạng).
  Future<int> flushPending() async {
    try {
      await _ref
          .read(syncServiceProvider)
          .triggerFlush(force: true)
          .timeout(const Duration(seconds: 8));
    } on TimeoutException {
      // Mạng quá chậm: coi như chưa gửi xong, bên dưới đếm số mục còn lại.
    }
    return _ref.read(outboxProvider).pendingCount();
  }

  /// Xoá mọi dữ liệu của tài khoản trên máy (không xoá trên server).
  Future<void> clear() async {
    final db = await _ref.read(databaseProvider).openIfAvailable();
    if (db != null) {
      await db.transaction((txn) async {
        for (final table in _userTables) {
          await txn.delete(table);
        }
      });
    }
    final outbox = _ref.read(outboxProvider);
    if (outbox is SQLiteOutbox) outbox.onCleared();
    final progress = _ref.read(progressServiceProvider)..clearLocal();
    if (progress is LocalProgressService) await progress.flushPendingWrites();
    await _refreshCards();
    await _storage.deleteKey(AppConstants.localDataOwnerKey);
  }

  /// Gọi ngay sau khi đăng nhập / đăng ký thành công, trước khi gửi hay kéo dữ liệu.
  Future<void> switchTo(String userId) async {
    final owner = await _storage.readString(AppConstants.localDataOwnerKey);
    if (owner != null && owner != userId) await clear();
    await _storage.writeString(AppConstants.localDataOwnerKey, userId);
  }

  /// Gửi dữ liệu đang chờ rồi lấy lại tiến độ và thẻ ôn của tài khoản. Lỗi mạng thì bỏ qua.
  Future<void> restore() async {
    try {
      final sync = _ref.read(syncServiceProvider);
      await sync.triggerFlush(force: true);
      await sync.pullAll();
      await _refreshCards();

      // Server chỉ giữ thẻ đã ôn ít nhất một lần: tạo lại thẻ mới của các bài đã đạt.
      final passed = {
        for (final e in _ref.read(progressServiceProvider).events)
          if (e.type == LearningEventType.lessonCompleted && (e.score ?? 0) >= kPassScore) e.refId,
      };
      if (passed.isEmpty) return;
      final lessons = await _ref.read(lessonRepositoryProvider).lessons();
      await _ref.read(srsServiceProvider).addWords([
        for (final lesson in lessons)
          if (passed.contains(lesson.code)) ...lesson.words,
      ]);
    } catch (error) {
      debugPrint('Tài khoản: chưa lấy lại được dữ liệu từ server ($error)');
    }
  }

  Future<void> _refreshCards() async {
    final srs = _ref.read(srsServiceProvider);
    if (srs is LocalSrsService) await srs.refreshDueCount();
  }
}

final localAccountDataProvider = Provider<LocalAccountData>(LocalAccountData.new);
