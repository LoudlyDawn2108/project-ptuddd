import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/contracts/models/learning_event.dart';
import '../../../core/contracts/models/lesson.dart';
import '../../../core/contracts/models/srs_card.dart';
import '../../../core/contracts/outbox.dart';
import '../../../core/contracts/progress_service.dart';
import '../../../core/contracts/srs_service.dart';
import '../../../core/storage/database_helper.dart';
import '../domain/sm2.dart';
import 'srs_card_store.dart';

final localSrsServiceProvider = Provider<LocalSrsService>((ref) {
  final store = AppConfig.fakeData
      ? MemorySrsCardStore()
      : SqliteSrsCardStore(ref.watch(databaseProvider));
  final service = LocalSrsService(
    store,
    ref.watch(outboxProvider),
    ref.watch(progressServiceProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

class LocalSrsService implements SrsService {
  final SrsCardStore _store;
  final Outbox _outbox;
  final ProgressService _progress;
  final _dueCountChanges = StreamController<int>.broadcast();

  /// Lúc bắt đầu xem thẻ hiện tại, để tính thời gian ôn vào mục tiêu phút học mỗi ngày.
  DateTime? _cardShownAt;

  LocalSrsService(this._store, this._outbox, this._progress);

  @override
  Stream<int> get dueCountChanges => _dueCountChanges.stream;

  @override
  Future<int> dueCount() async => (await _dueCards()).length;

  @override
  Future<List<Word>> dueWords({int limit = 20}) async {
    if (limit < 0) throw RangeError.value(limit, 'limit');
    final unique = <String, Word>{};
    for (final card in await _dueCards()) {
      unique.putIfAbsent(card.wordKey, () => card.word);
    }
    return unique.values.take(limit).toList();
  }

  @override
  Future<List<SrsCard>> dueCards({int limit = 20}) async {
    if (limit < 0) throw RangeError.value(limit, 'limit');
    _cardShownAt = DateTime.now();
    return (await _dueCards()).take(limit).toList();
  }

  Future<List<SrsCard>> _dueCards() async {
    final today = _dateOnly(DateTime.now());
    final due =
        (await _store.all())
            .where((card) => !_dateOnly(card.dueAt).isAfter(today))
            .toList()
          ..sort((a, b) => a.dueAt.compareTo(b.dueAt));
    return due;
  }

  @override
  Future<void> addWords(Iterable<Word> words) async {
    var changed = false;
    for (final word in words) {
      for (final type in SrsCardType.values) {
        final existing = await _store.getByWordAndType(word.key, type);
        if (existing != null) continue;
        await _store.put(SrsCard.newForWord(word, type));
        changed = true;
      }
    }
    if (changed) await _emitDueCount();
  }

  @override
  Future<SrsCard> reviewCard({
    required String cardId,
    required int quality,
  }) async {
    if (quality < 0 || quality > 5) {
      throw RangeError.range(quality, 0, 5, 'quality');
    }
    final card = await _store.get(cardId);
    if (card == null) throw StateError('Không tìm thấy thẻ ôn tập: $cardId');

    final reviewedAt = DateTime.now();
    // Bỏ máy giữa chừng thì chỉ tính tối đa 1 phút cho một thẻ.
    final durationSec = reviewedAt
        .difference(_cardShownAt ?? reviewedAt)
        .inSeconds
        .clamp(1, 60);
    _cardShownAt = reviewedAt;
    final result = reviewSm2(
      Sm2State(
        repetitions: card.repetitions,
        easeFactor: card.easeFactor,
        intervalDays: card.intervalDays,
      ),
      quality,
      reviewedAt,
    );
    final updated = card.copyWithReview(
      easeFactor: result.state.easeFactor,
      intervalDays: result.state.intervalDays,
      repetitions: result.state.repetitions,
      lapses: card.lapses + (quality < 3 ? 1 : 0),
      dueAt: result.nextReviewAt,
      reviewedAt: reviewedAt,
    );

    await _store.put(updated);
    try {
      await _outbox.enqueue(
        OutboxItem(kind: 'srs_card', id: updated.id, payload: updated.toJson()),
      );
      await _emitDueCount();
      await _progress.record(
        LearningEvent(
          type: LearningEventType.srsReview,
          xp: 1,
          durationSec: durationSec,
          refId: updated.wordKey,
          data: {'quality': quality, 'card_type': updated.cardType.wire},
        ),
      );
    } catch (error, stackTrace) {
      // Outbox cannot remove an item already enqueued before this rollback.
      try {
        await _store.put(card);
        await _emitDueCount();
      } catch (rollbackError, rollbackStackTrace) {
        Error.throwWithStackTrace(
          StateError(
            'Review failed ($error); restoring the card also failed ($rollbackError).',
          ),
          rollbackStackTrace,
        );
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
    return updated;
  }

  /// Bảng thẻ vừa thay đổi từ bên ngoài (kéo từ server, đổi tài khoản): báo lại số thẻ đến hạn.
  Future<void> refreshDueCount() => _emitDueCount();

  Future<void> _emitDueCount() async {
    final count = await dueCount();
    if (!_dueCountChanges.isClosed) _dueCountChanges.add(count);
  }

  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  void dispose() => _dueCountChanges.close();
}
