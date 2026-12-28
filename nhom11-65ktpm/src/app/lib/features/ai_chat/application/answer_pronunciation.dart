import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/models/pronunciation.dart';
import '../../../core/contracts/pronunciation_scorer.dart';
import '../../../core/contracts/speech_services.dart';
import '../../pronunciation/engine/cedict_pinyin_service.dart';
import '../../pronunciation/engine/pinyin_syllables.dart';
import '../data/models/ai_chat_models.dart';

/// Một câu người học vừa nói, giữ lại tới khi gửi để chấm phát âm.
class VoiceAnswer {
  /// Chữ máy nghe được, trước khi người học sửa trong ô nhập.
  final String heard;

  /// Câu trả lời mẫu người học đã chọn trước khi nói (nếu có).
  final SuggestedReply? sample;

  /// Chỉ có khi server chấm được từ âm thanh.
  final Recording? recording;
  final Duration duration;

  const VoiceAnswer({
    required this.heard,
    this.sample,
    this.recording,
    this.duration = const Duration(seconds: 1),
  });

  /// Xoá file ghi âm tạm: đã chấm xong hoặc người học bỏ câu này.
  Future<void> discard() async {
    final path = recording?.path;
    if (path == null) return;
    try {
      await File(path).delete();
    } catch (_) {}
  }
}

/// Kết quả chấm một câu nói trong phiên trò chuyện.
sealed class AnswerScore {
  const AnswerScore();
}

class AnswerScored extends AnswerScore {
  final PronunciationResult result;
  const AnswerScored(this.result);
}

/// Người học tự nói, không có câu mẫu để so, và máy nghe ra trọn câu. Chấm trên máy lúc này là
/// so chữ nghe được với chính nó nên luôn ra 100: báo đã nghe rõ chứ không cho điểm.
class AnswerHeardClearly extends AnswerScore {
  const AnswerHeardClearly();
}

/// Không đủ dữ kiện để chấm (vd. nói một đằng, gửi một câu khác hẳn).
class AnswerNotScored extends AnswerScore {
  const AnswerNotScored();
}

final answerPronunciationProvider = Provider<AnswerPronunciation>(
  (ref) => AnswerPronunciation(ref.watch(pinyinServiceProvider), ref.watch(pronunciationScorerProvider)),
);

/// Chấm phát âm câu trả lời bằng giọng nói: so câu người học muốn nói (câu đã gửi) với âm thanh,
/// hoặc với chữ máy nghe được khi chấm trên máy.
class AnswerPronunciation {
  final PinyinService _pinyin;
  final PronunciationScorer _scorer;

  AnswerPronunciation(this._pinyin, this._scorer);

  static final _hanzi = RegExp(r'[\u4e00-\u9fff]');

  /// Dưới mức này thì câu gửi đi không còn là câu vừa nói.
  static const _minCompleteness = 50;

  static List<String> _chars(String text) =>
      [for (final m in _hanzi.allMatches(CedictPinyinService.normalize(text))) m[0]!];

  /// Pinyin từng chữ; chữ không tra được là `null`. Ưu tiên cách đọc trong [known].
  Future<List<String?>> _syllables(List<String> chars, {Map<String, String> known = const {}}) async {
    if (chars.isEmpty) return const [];
    final text = chars.join();
    var parts = (await _pinyin.toPinyin(text)).trim().split(RegExp(r'\s+'));
    if (parts.length != chars.length) parts = splitPinyinByHanzi(text, parts.join(' ')).split(' ');
    return [
      for (var i = 0; i < chars.length; i++)
        known[chars[i]] ?? (parts.length == chars.length && parts[i] != '?' ? parts[i] : null),
    ];
  }

  /// Pinyin AI viết kèm câu mẫu, để đọc được cả chữ ngoài từ điển của app.
  static Map<String, String> _sampleReadings(SuggestedReply? sample) {
    if (sample == null) return const {};
    final chars = _chars(sample.hanzi);
    final plain = sample.pinyin.replaceAll(RegExp(r"[^\p{L}\s'’]", unicode: true), ' ');
    final parts = splitPinyinByHanzi(chars.join(), plain).split(' ');
    if (parts.length != chars.length) return const {};
    return {for (var i = 0; i < chars.length; i++) chars[i]: parts[i]};
  }

  /// Người học đọc câu mẫu nhưng máy nghe trệch vài âm (学生 → 学上): đủ số chữ và chữ nào cũng
  /// còn giống phụ âm đầu hoặc vần. Nói hẳn từ khác (学生 → 老师) thì không tính là đọc câu mẫu.
  Future<bool> isReadingOf(SuggestedReply sample, String heard) async {
    final want = _chars(sample.hanzi), got = _chars(heard);
    if (want.isEmpty || want.length != got.length) return false;
    if (listEquals(want, got)) return true;
    final expected = await _syllables(want);
    final actual = await _syllables(got);
    final readings = _sampleReadings(sample);
    for (var i = 0; i < want.length; i++) {
      if (want[i] == got[i]) continue;
      final e = expected[i] ?? readings[want[i]], a = actual[i];
      if (e == null || a == null) return false;
      final x = splitPinyin(e), y = splitPinyin(a);
      if (x.initial != y.initial && x.finalPart != y.finalPart) return false;
    }
    return true;
  }

  Future<AnswerScore> score(String sentence, VoiceAnswer voice) async {
    var chars = _chars(sentence);
    final heard = _chars(voice.heard);
    if (chars.isEmpty) return const AnswerNotScored();

    final sample = voice.sample;
    final readSample = sample != null && listEquals(chars, _chars(sample.hanzi));
    final hasTarget = readSample || !listEquals(chars, heard);
    if (!hasTarget && voice.recording?.path == null) return const AnswerHeardClearly();

    final dictionary = await _syllables(chars);
    final readings = readSample ? _sampleReadings(sample) : const <String, String>{};
    final expected = [for (var i = 0; i < chars.length; i++) dictionary[i] ?? readings[chars[i]]];
    // Chữ không biết đọc thì bỏ ra khỏi phần chấm, không trừ điểm người học.
    final kept = [for (var i = 0; i < chars.length; i++) if (expected[i] != null) i];
    if (kept.isEmpty) return const AnswerNotScored();
    final reference = [for (final i in kept) expected[i]!];
    final sameWords = listEquals(chars, heard);
    chars = [for (final i in kept) chars[i]];

    // Cùng một chữ thì đọc cùng một âm ở cả hai phía, tránh trừ oan chữ nhiều cách đọc.
    final known = {for (var i = 0; i < chars.length; i++) chars[i]: reference[i]};
    final actual = sameWords
        ? reference
        : [for (final s in await _syllables(heard, known: known)) s ?? '?'];

    final result = await _scorer.assess(
      referenceHanzi: chars.join(),
      referencePinyin: reference.join(' '),
      recording: voice.recording ?? Recording(path: null, duration: voice.duration),
      recognizedPinyin: actual.isEmpty ? null : actual.join(' '),
      recognizedText: voice.heard,
    );
    if (result.syllables.isEmpty) return const AnswerNotScored();
    if (result.source == ScoringSource.offline) {
      if (!hasTarget) return const AnswerHeardClearly();
      if (result.completeness < _minCompleteness) return const AnswerNotScored();
    }
    return AnswerScored(result);
  }
}
