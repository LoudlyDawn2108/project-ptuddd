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
      words: [
        Word(
          code: 'ni-hao',
          hanzi: '你好',
          pinyin: 'nǐ hǎo',
          meaningVi: 'xin chào',
          lessonCode: 'hsk1-greetings-01',
        ),
      ],
    ),
    Lesson(
      id: 2,
      code: 'hsk1-family-01',
      level: 'HSK1',
      order: 2,
      title: 'Gia đình',
      words: [
        Word(
          code: 'jia',
          hanzi: '家',
          pinyin: 'jiā',
          meaningVi: 'nhà',
          lessonCode: 'hsk1-family-01',
        ),
      ],
    ),
  ];
  const remoteLessons = [
    Lesson(
      id: 91,
      code: 'hsk1-greetings-01',
      level: 'HSK1',
      order: 1,
      title: 'Chào hỏi',
      words: [
        Word(
          code: 'ni-hao',
          hanzi: '你好',
          pinyin: 'nǐ hǎo',
          meaningVi: 'xin chào',
          lessonCode: 'hsk1-greetings-01',
        ),
      ],
    ),
    Lesson(
      id: 47,
      code: 'hsk1-family-01',
      level: 'HSK1',
      order: 2,
      title: 'Gia đình',
      words: [
        Word(
          code: 'jia',
          hanzi: '家',
          pinyin: 'jiā',
          meaningVi: 'nhà',
          lessonCode: 'hsk1-family-01',
        ),
      ],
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
      null,
    ]);
    expect(remote.stages.single.nodes[0].status, NodeStatus.completed);
    expect(remote.stages.single.nodes[1].status, NodeStatus.available);
    expect(remote.stages.single.nodes.last.status, NodeStatus.locked);
    expect(remote.stages.single.nodes.last.title, 'Kiểm tra cuối chặng');
    expect(remote.stages.single.nodes.last.xpReward, 50);
  });

  test(
    'quiz progress stays attached to stable node ids after catalog changes',
    () async {
      final initial = await FakePathRepository(
        _Lessons(lessons),
        const [],
      ).loadPath();
      final initialIds = {
        for (final node in initial.stages.single.nodes)
          if (node.lessonCode != null) node.lessonCode!: node.id,
      };
      final changedLessons = [
        const Lesson(
          id: 3,
          code: 'hsk1-extra-00',
          level: 'HSK1',
          order: 1,
          title: 'Bài mới',
          words: [],
        ),
        const Lesson(
          id: 1,
          code: 'hsk1-greetings-01',
          level: 'HSK1',
          order: 2,
          title: 'Chào hỏi',
          words: [],
        ),
        const Lesson(
          id: 2,
          code: 'hsk1-family-01',
          level: 'HSK1',
          order: 3,
          title: 'Gia đình',
          words: [],
        ),
      ];
      final changed = await FakePathRepository(_Lessons(changedLessons), [
        LearningEvent(
          type: LearningEventType.quizCompleted,
          refId: 'node-${initialIds['hsk1-family-01']}',
          score: 96,
        ),
      ]).loadPath();
      final familyNode = changed.stages.single.nodes.singleWhere(
        (node) => node.lessonCode == 'hsk1-family-01',
      );

      expect(familyNode.id, initialIds['hsk1-family-01']);
      expect(familyNode.status, NodeStatus.completed);
      expect(familyNode.stars, 3);
    },
  );

  test('quiz progress resolves by lesson code', () async {
    final path = await FakePathRepository(_Lessons(remoteLessons), [
      LearningEvent(
        type: LearningEventType.quizCompleted,
        refId: 'hsk1-family-01',
        score: 96,
      ),
    ]).loadPath();

    final familyNode = path.stages.single.nodes.singleWhere(
      (node) => node.lessonCode == 'hsk1-family-01',
    );
    expect(familyNode.status, NodeStatus.completed);
  });

  test('legacy sequential quiz node ids map to a lesson code', () async {
    final path = await FakePathRepository(_Lessons(lessons), [
      LearningEvent(
        type: LearningEventType.quizCompleted,
        refId: 'node-2',
        score: 96,
      ),
    ]).loadPath();

    final familyNode = path.stages.single.nodes.singleWhere(
      (node) => node.lessonCode == 'hsk1-family-01',
    );
    expect(familyNode.status, NodeStatus.completed);
  });

  test('legacy plain numeric quiz node ids map to a lesson code', () async {
    final path = await FakePathRepository(_Lessons(lessons), [
      LearningEvent(
        type: LearningEventType.quizCompleted,
        refId: '2',
        score: 96,
      ),
    ]).loadPath();

    final familyNode = path.stages.single.nodes.singleWhere(
      (node) => node.lessonCode == 'hsk1-family-01',
    );
    expect(familyNode.status, NodeStatus.completed);
  });

  test('stable node id collisions are resolved deterministically', () async {
    const collidingLessons = [
      Lesson(id: 1, code: 'Aa', level: 'HSK1', order: 1, title: 'A', words: []),
      Lesson(id: 2, code: 'BB', level: 'HSK1', order: 2, title: 'B', words: []),
    ];
    final first = await FakePathRepository(
      _Lessons(collidingLessons),
      const [],
    ).loadPath();
    final reordered = await FakePathRepository(
      _Lessons(collidingLessons.reversed.toList()),
      const [],
    ).loadPath();
    final firstIds = {
      for (final node in first.stages.single.nodes)
        if (node.lessonCode != null) node.lessonCode!: node.id,
    };
    final reorderedIds = {
      for (final node in reordered.stages.single.nodes)
        if (node.lessonCode != null) node.lessonCode!: node.id,
    };

    expect(firstIds.values.toSet(), hasLength(2));
    expect(reorderedIds, firstIds);
  });

  test('placement_completed unlocks prior lessons for HSK1', () async {
    final fiveLessons = [
      for (var i = 1; i <= 5; i++)
        Lesson(
          id: i,
          code: 'hsk1-l0$i',
          level: 'HSK1',
          order: i,
          title: 'Bài $i',
          words: const [
            Word(
              code: 'w1',
              hanzi: '你',
              pinyin: 'nǐ',
              meaningVi: 'bạn',
              lessonCode: 'hsk1-l01',
            ),
          ],
        ),
    ];
    final path = await FakePathRepository(_Lessons(fiveLessons), [
      LearningEvent(
        type: LearningEventType.placementCompleted,
        score: 60,
        data: {'level': 'HSK1'},
      ),
    ]).loadPath();
    final statuses = path.stages.single.nodes.map((n) => n.status).toList();
    expect(statuses, [
      NodeStatus.completed,
      NodeStatus.completed,
      NodeStatus.completed,
      NodeStatus.available,
      NodeStatus.locked,
      NodeStatus.locked,
    ]);
  });

  test('HSK1 and HSK2 stages include stage_test node while PINYIN does not', () async {
    const multiLevelLessons = [
      Lesson(
        id: 1,
        code: 'pinyin-tones-01',
        level: 'PINYIN',
        order: 1,
        title: 'Thanh điệu',
        words: [
          Word(
            code: 'ma',
            hanzi: '妈',
            pinyin: 'mā',
            meaningVi: 'mẹ',
            lessonCode: 'pinyin-tones-01',
          ),
        ],
      ),
      Lesson(
        id: 2,
        code: 'hsk1-greetings-01',
        level: 'HSK1',
        order: 1,
        title: 'Chào hỏi',
        words: [
          Word(
            code: 'ni-hao',
            hanzi: '你好',
            pinyin: 'nǐ hǎo',
            meaningVi: 'xin chào',
            lessonCode: 'hsk1-greetings-01',
          ),
        ],
      ),
      Lesson(
        id: 3,
        code: 'hsk2-family-01',
        level: 'HSK2',
        order: 1,
        title: 'Gia đình HSK2',
        words: [
          Word(
            code: 'ba-ba',
            hanzi: '爸爸',
            pinyin: 'bàba',
            meaningVi: 'bố',
            lessonCode: 'hsk2-family-01',
          ),
        ],
      ),
    ];

    final initial = await FakePathRepository(
      _Lessons(multiLevelLessons),
      const [],
    ).loadPath();

    expect(initial.stages.map((s) => s.level), ['PINYIN', 'HSK1', 'HSK2']);
    expect(initial.stages[0].nodes, hasLength(1));
    expect(initial.stages[1].nodes, hasLength(2));
    expect(initial.stages[1].nodes.last.lessonId, isNull);
    expect(initial.stages[1].nodes.last.title, 'Kiểm tra cuối chặng');
    expect(initial.stages[1].nodes.last.xpReward, 50);
    expect(initial.stages[2].nodes, hasLength(2));
    expect(initial.stages[2].nodes.last.lessonId, isNull);
    expect(initial.stages[2].nodes.last.title, 'Kiểm tra cuối chặng');
    expect(initial.stages[2].nodes.last.xpReward, 50);

    final hsk1StageTestId = initial.stages[1].nodes.last.id;
    final afterHsk1StageTest = await FakePathRepository(
      _Lessons(multiLevelLessons),
      [
        LearningEvent(
          type: LearningEventType.lessonCompleted,
          refId: 'pinyin-tones-01',
          score: 90,
        ),
        LearningEvent(
          type: LearningEventType.lessonCompleted,
          refId: 'hsk1-greetings-01',
          score: 88,
        ),
        LearningEvent(
          type: LearningEventType.quizCompleted,
          refId: '$hsk1StageTestId',
          score: 80,
        ),
      ],
    ).loadPath();

    expect(afterHsk1StageTest.stages[1].nodes.last.status, NodeStatus.completed);
    expect(afterHsk1StageTest.stages[2].nodes.first.status, NodeStatus.available);
    expect(afterHsk1StageTest.nextNodeId, afterHsk1StageTest.stages[2].nodes.first.id);
  });

  test('placement_completed HSK2 unlocks HSK1 stage_test and opens HSK2', () async {
    const multiLevelLessons = [
      Lesson(
        id: 1,
        code: 'hsk1-greetings-01',
        level: 'HSK1',
        order: 1,
        title: 'Chào hỏi',
        words: [
          Word(
            code: 'ni-hao',
            hanzi: '你好',
            pinyin: 'nǐ hǎo',
            meaningVi: 'xin chào',
            lessonCode: 'hsk1-greetings-01',
          ),
        ],
      ),
      Lesson(
        id: 2,
        code: 'hsk2-family-01',
        level: 'HSK2',
        order: 1,
        title: 'Gia đình HSK2',
        words: [
          Word(
            code: 'ba-ba',
            hanzi: '爸爸',
            pinyin: 'bàba',
            meaningVi: 'bố',
            lessonCode: 'hsk2-family-01',
          ),
        ],
      ),
    ];

    final path = await FakePathRepository(
      _Lessons(multiLevelLessons),
      [
        LearningEvent(
          type: LearningEventType.placementCompleted,
          score: 85,
          data: {'level': 'HSK2'},
        ),
      ],
    ).loadPath();

    expect(path.stages[0].nodes.every((n) => n.status == NodeStatus.completed), isTrue);
    expect(path.stages[1].nodes.first.status, NodeStatus.available);
    expect(path.stages[1].nodes.last.status, NodeStatus.locked);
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
