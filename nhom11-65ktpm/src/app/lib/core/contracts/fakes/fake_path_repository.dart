import 'dart:convert';

import '../fake_implementation.dart';
import '../lesson_repository.dart';
import '../models/learning_event.dart';
import '../models/lesson.dart';
import '../models/path.dart';
import '../path_repository.dart';

/// Bản giả: dựng bản đồ từ danh sách bài (gom theo cấp độ thành các chặng) và
/// tính trạng thái, sao từ sự kiện `lesson_completed` / `quiz_completed`.
///
/// Không ghi sự kiện nào: `lesson_completed` do màn Bài học (#19) ghi.
/// Bản thật sẽ gọi `GET /api/path`.
class FakePathRepository with FakeImplementation implements PathRepository {
  FakePathRepository(this._lessons, this._events);

  final LessonRepository _lessons;
  final List<LearningEvent> _events;

  static const _levelOrder = ['PINYIN', 'HSK1', 'HSK2'];
  static const _levelTitles = {
    'PINYIN': 'Ngữ âm Pinyin',
    'HSK1': 'HSK 1',
    'HSK2': 'HSK 2',
  };

  static int _stableNodeId(String code) {
    var hash = 0;
    for (final byte in utf8.encode(code)) {
      hash = ((hash * 31) + byte) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }

  @override
  Future<PathMap> loadPath() async {
    final lessons = await _lessons.lessons();

    // Gom bài theo cấp độ, giữ thứ tự PINYIN -> HSK1 -> HSK2 (cấp lạ xếp sau).
    final byLevel = <String, List<Lesson>>{};
    for (final l in lessons) {
      byLevel.putIfAbsent(l.level, () => []).add(l);
    }
    for (final levelLessons in byLevel.values) {
      levelLessons.sort((a, b) {
        final order = a.order.compareTo(b.order);
        return order != 0 ? order : a.code.compareTo(b.code);
      });
    }
    final levels = byLevel.keys.toList()
      ..sort((a, b) {
        int rank(String x) {
          final i = _levelOrder.indexOf(x);
          return i < 0 ? _levelOrder.length : i;
        }

        final r = rank(a).compareTo(rank(b));
        return r != 0 ? r : a.compareTo(b);
      });

    final stages = <PathStage>[];
    final nodeIdByLessonCode = <String, int>{};
    final lessonCodeByNodeId = <int, String>{};
    for (var i = 0; i < levels.length; i++) {
      final level = levels[i];
      final nodes = <PathNode>[];
      for (final lesson in byLevel[level]!) {
        final nodeId = _stableNodeId(lesson.code);
        final existingCode = lessonCodeByNodeId[nodeId];
        if (existingCode != null && existingCode != lesson.code) {
          throw StateError(
            'Mã bài học "$existingCode" và "${lesson.code}" tạo trùng node id.',
          );
        }
        lessonCodeByNodeId[nodeId] = lesson.code;
        nodeIdByLessonCode[lesson.code] = nodeId;
        nodes.add(
          PathNode(
            id: nodeId,
            title: lesson.title,
            order: lesson.order,
            lessonId: lesson.id,
            lessonCode: lesson.code,
          ),
        );
      }
      stages.add(
        PathStage(
          id: i + 1,
          order: i + 1,
          level: level,
          title: 'Chặng ${i + 1} · ${_levelTitles[level] ?? level}',
          nodes: nodes,
        ),
      );
    }

    return buildPathMap(stages, _bestScores(nodeIdByLessonCode));
  }

  /// Tiến độ bài học được nhận diện bằng mã nội dung, không dùng serverId.
  Map<int, double> _bestScores(Map<String, int> nodeIdByLessonCode) {
    final best = <int, double>{};

    void keepMax(int nodeId, double score) {
      final old = best[nodeId];
      if (old == null || score > old) best[nodeId] = score;
    }

    for (final e in _events) {
      final score = e.score;
      final ref = e.refId;
      if (score == null || ref == null) continue;
      switch (e.type) {
        case LearningEventType.lessonCompleted:
          final id = nodeIdByLessonCode[ref];
          if (id != null) keepMax(id, score);
          break;
        case LearningEventType.quizCompleted:
          // ref_id là id node (vd. "4" hoặc "node-4").
          final m = RegExp(r'(\d+)$').firstMatch(ref);
          if (m != null) keepMax(int.parse(m.group(1)!), score);
        default:
          break;
      }
    }
    return best;
  }
}
