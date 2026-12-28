import '../../../core/contracts/models/learning_event.dart';
import '../../../core/contracts/models/pronunciation.dart';

/// Sự kiện học tập cho một lần chấm phát âm, dùng chung cho màn luyện phát âm và câu nói
/// trong Trợ lý AI để thống kê theo thanh điệu, XP và huy hiệu tính giống nhau.
LearningEvent pronunciationScoredEvent(
  PronunciationResult result, {
  required String refId,
  required int durationSec,
}) {
  final sums = <String, double>{}, counts = <String, int>{};
  for (final s in result.syllables.where((s) => s.expected.tone > 0)) {
    final k = '${s.expected.tone}';
    sums[k] = (sums[k] ?? 0) + s.score;
    counts[k] = (counts[k] ?? 0) + 1;
  }
  return LearningEvent(
    type: LearningEventType.pronunciationScored,
    score: result.overall,
    // Server giới hạn ref_id 64 ký tự; câu nói trong chat có thể dài hơn.
    refId: refId.length > 64 ? refId.substring(0, 64) : refId,
    xp: result.overall >= 90 ? 5 : 2,
    durationSec: durationSec,
    data: {
      'tones': {for (final k in sums.keys) k: (sums[k]! / counts[k]!).round()},
      'source': result.source.name,
    },
  );
}
