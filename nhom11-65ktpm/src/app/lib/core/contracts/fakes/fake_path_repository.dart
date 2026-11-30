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
  static const _stageTestLevels = {'HSK1', 'HSK2'};
  static const _stageTestTitle = 'Kiểm tra cuối chặng';
  static const _stageTestXpReward = 50;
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

  // Collision fallback is deterministic, but adding an earlier colliding code
  // can shift IDs assigned to later codes.
  static Map<String, int> _stableNodeIds(Iterable<String> codes) {
    final usedIds = <int>{};
    final idsByCode = <String, int>{};
    final sortedCodes = codes.toSet().toList()..sort();

    for (final code in sortedCodes) {
      var id = _stableNodeId(code);
      while (!usedIds.add(id)) {
        id = (id + 1) & 0x7fffffff;
        if (id == 0) id = 1;
      }
      idsByCode[code] = id;
    }

    return idsByCode;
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
    final nodeIdByCode = <String, int>{};
    final stageTestNodeIdByLevel = <String, int>{};
    final legacyNodeCodeById = <int, String>{};
    final stableNodeIds = _stableNodeIds(lessons.map((lesson) => lesson.code));
    final usedNodeIds = stableNodeIds.values.toSet();
    final allNodeIds = Set<int>.of(usedNodeIds);

    int allocateStageTestId(String code) {
      var id = _stableNodeId(code);
      while (!usedNodeIds.add(id)) {
        id = (id + 1) & 0x7fffffff;
        if (id == 0) id = 1;
      }
      allNodeIds.add(id);
      return id;
    }

    var legacyNodeId = 1;
    for (var i = 0; i < levels.length; i++) {
      final level = levels[i];
      final nodes = <PathNode>[];
      for (final lesson in byLevel[level]!) {
        final nodeId = stableNodeIds[lesson.code]!;
        nodeIdByCode[lesson.code] = nodeId;
        legacyNodeCodeById[legacyNodeId++] = lesson.code;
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
      if (_stageTestLevels.contains(level) &&
          nodes.every((node) => node.lessonId != null)) {
        final stageTestCode = 'stage-test-${level.toLowerCase()}';
        final stageTestId = allocateStageTestId(stageTestCode);
        stageTestNodeIdByLevel[level] = stageTestId;
        nodeIdByCode[stageTestCode] = stageTestId;
        nodes.add(
          PathNode(
            id: stageTestId,
            title: _stageTestTitle,
            order: (nodes.isEmpty ? 0 : nodes.last.order) + 1,
            lessonId: null,
            lessonCode: null,
            xpReward: _stageTestXpReward,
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

    return buildPathMap(
      stages,
      _bestScores(
        nodeIdByCode: nodeIdByCode,
        stageTestNodeIdByLevel: stageTestNodeIdByLevel,
        allNodeIds: allNodeIds,
        legacyNodeCodeById: legacyNodeCodeById,
        lessons: lessons,
      ),
    );
  }

  /// Tiến độ bài học được nhận diện bằng mã nội dung, không dùng serverId.
  Map<int, double> _bestScores({
    required Map<String, int> nodeIdByCode,
    required Map<String, int> stageTestNodeIdByLevel,
    required Set<int> allNodeIds,
    required Map<int, String> legacyNodeCodeById,
    required List<Lesson> lessons,
  }) {
    final best = <int, double>{
      for (final lesson in lessons)
        if (lesson.words.isEmpty) nodeIdByCode[lesson.code]!: kPassScore,
    };

    void keepMax(int nodeId, double score) {
      final old = best[nodeId];
      if (old == null || score > old) best[nodeId] = score;
    }

    for (final e in _events) {
      if (e.type == LearningEventType.placementCompleted) {
        final assigned = e.data?['level'] as String?;
        if (assigned == 'HSK1' || assigned == 'HSK2') {
          final ordered = [...lessons]
            ..sort((a, b) {
              int rank(String x) {
                final i = _levelOrder.indexOf(x);
                return i < 0 ? _levelOrder.length : i;
              }

              final r = rank(a.level).compareTo(rank(b.level));
              if (r != 0) return r;
              final order = a.order.compareTo(b.order);
              return order != 0 ? order : a.code.compareTo(b.code);
            });
          final pinyinLessons = ordered.where((l) => l.level == 'PINYIN');
          for (final l in pinyinLessons) {
            final id = nodeIdByCode[l.code];
            if (id != null) keepMax(id, kPassScore);
          }
          final hsk1Lessons = ordered.where((l) => l.level == 'HSK1').toList();
          final unlockHsk1Count = assigned == 'HSK2'
              ? hsk1Lessons.length
              : (hsk1Lessons.length > 3 ? 3 : (hsk1Lessons.length > 1 ? hsk1Lessons.length - 1 : 0));
          for (var i = 0; i < unlockHsk1Count; i++) {
            final id = nodeIdByCode[hsk1Lessons[i].code];
            if (id != null) keepMax(id, kPassScore);
          }
          if (assigned == 'HSK2') {
            final hsk1StageTestId = stageTestNodeIdByLevel['HSK1'];
            if (hsk1StageTestId != null) {
              keepMax(hsk1StageTestId, kPassScore);
            }
          }
        }
        continue;
      }
      final score = e.score;
      final ref = e.refId;
      if (score == null || ref == null) continue;
      switch (e.type) {
        case LearningEventType.lessonCompleted:
          final id = nodeIdByCode[ref];
          if (id != null) keepMax(id, score);
          break;
        case LearningEventType.quizCompleted:
          final nodeId = nodeIdByCode[ref];
          if (nodeId != null) {
            keepMax(nodeId, score);
            break;
          }
          // Resolve old sequential IDs through the current ordered catalog.
          final match = RegExp(r'^(?:node-)?(\d+)$').firstMatch(ref);
          final legacyId = match == null ? null : int.tryParse(match.group(1)!);
          if (legacyId != null) {
            final legacyCode = legacyNodeCodeById[legacyId];
            final resolvedId = legacyCode == null
                ? (allNodeIds.contains(legacyId) ? legacyId : null)
                : nodeIdByCode[legacyCode];
            if (resolvedId != null) keepMax(resolvedId, score);
          }
        default:
          break;
      }
    }
    return best;
  }
}
