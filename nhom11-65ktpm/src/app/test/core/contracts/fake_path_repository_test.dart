import 'package:chailish/core/contracts/fakes/fake_path_repository.dart';
import 'package:chailish/core/contracts/lesson_repository.dart';
import 'package:chailish/core/contracts/models/learning_event.dart';
import 'package:chailish/core/contracts/models/lesson.dart';
import 'package:chailish/core/contracts/models/path.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const lessons = [
    Lesson(
      id: 1,
      code: 'hsk1-greetings-01',
      level: 'HSK1',
      order: 1,
      title: 'Chào hỏi',
      words: [],
    ),
    Lesson(
      id: 2,
      code: 'hsk1-family-01',
      level: 'HSK1',
      order: 2,
      title: 'Gia đình',
      words: [],
    ),
  ];
  const remoteLessons = [
    Lesson(
      id: 91,
      code: 'hsk1-greetings-01',
      level: 'HSK1',
      order: 1,
      title: 'Chào hỏi',
      words: [],
    ),
    Lesson(
      id: 47,
      code: 'hsk1-family-01',
      level: 'HSK1',
      order: 2,
      title: 'Gia đình',
      words: [],
    ),
  ];
  final events = [
    LearningEvent(
      type: LearningEventType.lessonCompleted,
      refId: 'hsk1-greetings-01',
      score: 90,
    ),
  ];

  test('roadmap progress stays attached to lesson code across different server ids', () async {
    final local = await FakePathRepository(
      _Lessons(lessons),
      events,
    ).loadPath();
    final remote = await FakePathRepository(
      _Lessons(remoteLessons),
      events,
    ).loadPath();

    expect(
      local.stages.single.nodes.map((node) => node.id),
      remote.stages.single.nodes.map((node) => node.id),
    );
    expect(local.stages.single.nodes.map((node) => node.lessonCode), [
      'hsk1-greetings-01',
      'hsk1-family-01',
    ]);
    expect(remote.stages.single.nodes.first.status, NodeStatus.completed);
    expect(remote.stages.single.nodes.last.status, NodeStatus.available);
  });
}

class _Lessons implements LessonRepository {
  final List<Lesson> _items;

  _Lessons(this._items);

  @override
  Future<List<Lesson>> lessons() async => _items;

  @override
  Future<Lesson?> lessonById(int id) async {
    for (final lesson in _items) {
      if (lesson.id == id) return lesson;
    }
    return null;
  }

  @override
  Future<Lesson?> lessonByCode(String code) async {
    for (final lesson in _items) {
      if (lesson.code == code) return lesson;
    }
    return null;
  }
}
