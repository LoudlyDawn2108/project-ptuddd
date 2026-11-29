import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'fake_implementation.dart';
import 'lesson_repository.dart';
import 'models/lesson.dart';
import 'models/srs_card.dart';

/// Kho thẻ ôn tập SM-2. Chủ sở hữu: **Hoa** (#20).
///
/// Người dùng khác: Trang chủ (#31) hiện [dueCount]; Bài học (#19) gọi [addWords]
/// khi học xong bài; Huy hiệu (#21) đếm từ đã thuộc qua sự kiện `srs_review`.
abstract class SrsService {
  /// Số thẻ cần ôn hôm nay.
  Future<int> dueCount();

  /// Phát số lượng mới khi thẻ được thêm hoặc chấm điểm.
  Stream<int> get dueCountChanges;

  /// Các từ cần ôn hôm nay (tối đa [limit]).
  Future<List<Word>> dueWords({int limit = 20});

  /// Các thẻ cần ôn hôm nay (tối đa [limit]).
  Future<List<SrsCard>> dueCards({int limit = 20});

  /// Thêm từ vào kho thẻ (bỏ qua từ đã có).
  Future<void> addWords(Iterable<Word> words);

  /// Chấm một thẻ theo chất lượng SM-2 (0..5).
  Future<SrsCard> reviewCard({required String cardId, required int quality});
}

final srsServiceProvider = Provider<SrsService>((ref) {
  final service = FakeSrsService(ref.watch(lessonRepositoryProvider));
  ref.onDispose(service.dispose);
  return service;
});

final srsDueCountProvider = StreamProvider<int>((ref) async* {
  final service = ref.watch(srsServiceProvider);
  final changes = StreamIterator<int>(service.dueCountChanges);
  try {
    var nextChange = changes.moveNext();
    yield await service.dueCount();
    while (await nextChange) {
      yield changes.current;
      nextChange = changes.moveNext();
    }
  } finally {
    await changes.cancel();
  }
});

/// Bản giả: coi từ của 2 bài đầu là đã học và tạo đủ ba loại thẻ.
class FakeSrsService with FakeImplementation implements SrsService {
  final LessonRepository _lessons;
  final _added = <String, Word>{};
  final _dueCountChanges = StreamController<int>.broadcast();

  FakeSrsService(this._lessons);

  @override
  Stream<int> get dueCountChanges => _dueCountChanges.stream;

  Future<List<Word>> _learnedWords() async {
    final all = await _lessons.lessons();
    final learned = [for (final l in all.take(2)) ...l.words, ..._added.values];
    return {for (final word in learned) word.key: word}.values.toList();
  }

  Future<List<SrsCard>> _dueCards() async {
    final words = await _learnedWords();
    return [
      for (var index = 0; index < words.length; index++)
        if (index.isEven)
          for (final type in SrsCardType.values)
            SrsCard.newForWord(words[index], type),
    ];
  }

  @override
  Future<int> dueCount() async => (await _dueCards()).length;

  @override
  Future<List<Word>> dueWords({int limit = 20}) async {
    if (limit < 0) throw RangeError.value(limit, 'limit');
    final words = <String, Word>{};
    for (final card in await _dueCards()) {
      words.putIfAbsent(card.wordKey, () => card.word);
    }
    return words.values.take(limit).toList();
  }

  @override
  Future<List<SrsCard>> dueCards({int limit = 20}) async {
    if (limit < 0) throw RangeError.value(limit, 'limit');
    return _dueCards().then((cards) => cards.take(limit).toList());
  }

  @override
  Future<void> addWords(Iterable<Word> words) async {
    for (final w in words) {
      _added[w.key] = w;
    }
    final count = await dueCount();
    if (!_dueCountChanges.isClosed) _dueCountChanges.add(count);
  }

  @override
  Future<SrsCard> reviewCard({
    required String cardId,
    required int quality,
  }) async {
    throw UnsupportedError('FakeSrsService không hỗ trợ chấm thẻ.');
  }

  void dispose() => _dueCountChanges.close();
}
