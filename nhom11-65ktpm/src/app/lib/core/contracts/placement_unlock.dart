import 'models/learning_event.dart';
import 'models/lesson.dart';

const _levelOrder = ['PINYIN', 'HSK1', 'HSK2'];

int _levelRank(String level) {
  final i = _levelOrder.indexOf(level);
  return i < 0 ? _levelOrder.length : i;
}

/// Mã các bài được bỏ qua nhờ kết quả kiểm tra đầu vào (coi như đã đạt để mở bài sau).
///
/// Cùng quy tắc với server (`_unlock_path_for_level` trong `app/api/routes/placement.py`):
/// HSK1 bỏ qua phần Pinyin và 3 bài HSK1 đầu, HSK2 bỏ qua toàn bộ Pinyin và HSK1.
/// Bản đồ lộ trình và màn bài học dùng chung hàm này để không mở khóa lệch nhau.
Set<String> lessonsPassedByPlacement(Iterable<Lesson> lessons, Iterable<LearningEvent> events) {
  final levels = {
    for (final e in events)
      if (e.type == LearningEventType.placementCompleted) e.data?['level'],
  };
  if (!levels.contains('HSK1') && !levels.contains('HSK2')) return const {};

  final ordered = [...lessons]
    ..sort((a, b) {
      final rank = _levelRank(a.level).compareTo(_levelRank(b.level));
      if (rank != 0) return rank;
      final order = a.order.compareTo(b.order);
      return order != 0 ? order : a.code.compareTo(b.code);
    });
  final hsk1 = ordered.where((l) => l.level == 'HSK1').toList();
  final skipped = levels.contains('HSK2')
      ? hsk1.length
      : (hsk1.length > 3 ? 3 : (hsk1.length > 1 ? hsk1.length - 1 : 0));
  return {
    for (final l in ordered)
      if (l.level == 'PINYIN') l.code,
    for (final l in hsk1.take(skipped)) l.code,
  };
}
