import 'dart:async';

import 'package:chailish/core/contracts/fakes/fake_path_repository.dart';
import 'package:chailish/core/contracts/lesson_repository.dart';
import 'package:chailish/core/contracts/models/learning_event.dart';
import 'package:chailish/core/contracts/models/lesson.dart';
import 'package:chailish/core/contracts/models/srs_card.dart';
import 'package:chailish/core/contracts/models/path.dart';
import 'package:chailish/core/contracts/progress_service.dart';
import 'package:chailish/core/contracts/speech_services.dart';
import 'package:chailish/core/contracts/srs_service.dart';
import 'package:chailish/features/lessons/presentation/lesson_providers.dart';
import 'package:chailish/features/lessons/presentation/screens/lesson_detail_screen.dart';
import 'package:chailish/features/lessons/presentation/screens/lesson_list_screen.dart';
import 'package:chailish/features/lessons/presentation/screens/lesson_practice_screen.dart';
import 'package:chailish/features/lessons/presentation/screens/word_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _TestLessonRepository lessons;
  late _RecordingProgressService progress;
  late _RecordingSrsService srs;
  late _RecordingTtsService tts;
  GoRouter? router;

  setUp(() {
    lessons = _TestLessonRepository(_sampleLessons);
    progress = _RecordingProgressService();
    srs = _RecordingSrsService();
    tts = _RecordingTtsService();
  });

  tearDown(() {
    router?.dispose();
    progress.dispose();
  });

  test('điểm tốt nhất quyết định sao và mở khóa bài kế tiếp', () {
    final events = [
      LearningEvent(
        type: LearningEventType.lessonCompleted,
        refId: 'hsk1-greetings-01',
        score: 85,
      ),
      LearningEvent(
        type: LearningEventType.lessonCompleted,
        refId: 'hsk1-family-02',
        score: 69,
      ),
    ];
    final state = buildLessonProgress(_sampleLessons, events);

    expect(state['hsk1-greetings-01']?.stars, 2);
    expect(state['hsk1-family-02']?.unlocked, isTrue);
    expect(state['hsk2-travel-01']?.unlocked, isTrue);
  });

  test('empty lessons do not block later lessons in the unlock chain', () {
    final state = buildLessonProgress(_sampleLessons, [
      LearningEvent(
        type: LearningEventType.lessonCompleted,
        refId: 'hsk1-greetings-01',
        score: 85,
      ),
    ]);

    expect(state['hsk1-family-02']?.unlocked, isTrue);
    expect(state['hsk2-travel-01']?.unlocked, isTrue);
  });

  test('empty lessons do not lock later roadmap nodes', () async {
    final map = await FakePathRepository(lessons, [
      LearningEvent(
        type: LearningEventType.lessonCompleted,
        refId: 'hsk1-greetings-01',
        score: 85,
      ),
    ]).loadPath();

    final hsk2Node = map.stages
        .expand((stage) => stage.nodes)
        .singleWhere((node) => node.lessonId == 3);
    expect(hsk2Node.status, NodeStatus.completed);
  });

  group('kiểm tra đầu vào', () {
    Lesson lesson(String level, int order) => Lesson(
      id: (level == 'HSK1' ? 0 : 100) + order,
      code: '${level.toLowerCase()}-$order',
      level: level,
      order: order,
      title: '$level bài $order',
      words: [
        Word(code: 'w', hanzi: '好', pinyin: 'hǎo', meaningVi: 'tốt', lessonCode: '${level.toLowerCase()}-$order'),
      ],
    );
    final lessons = [
      for (var i = 1; i <= 5; i++) lesson('HSK1', i),
      for (var i = 1; i <= 2; i++) lesson('HSK2', i),
    ];
    LearningEvent placement(String level) =>
        LearningEvent(type: LearningEventType.placementCompleted, score: 80, data: {'level': level});

    test('đạt HSK2 thì mở bài HSK2 đầu tiên và mọi bài HSK1', () {
      final events = [placement('HSK2')];
      final state = buildLessonProgress(lessons, events);
      expect(state['hsk2-1']?.unlocked, isTrue);
      expect(state['hsk1-5']?.unlocked, isTrue);
      expect(state['hsk2-2']?.unlocked, isFalse);
      expect(currentLesson(lessons, events)?.code, 'hsk2-1');
    });

    test('đạt HSK1 thì bắt đầu từ bài 4', () {
      final events = [placement('HSK1')];
      final state = buildLessonProgress(lessons, events);
      expect(state['hsk1-4']?.unlocked, isTrue);
      expect(state['hsk1-5']?.unlocked, isFalse);
      expect(currentLesson(lessons, events)?.code, 'hsk1-4');
    });

    test('mới bắt đầu thì học từ bài 1', () {
      final events = [placement('beginner')];
      expect(buildLessonProgress(lessons, events)['hsk1-2']?.unlocked, isFalse);
      expect(currentLesson(lessons, events)?.code, 'hsk1-1');
    });

    test('bài học và bản đồ lộ trình mở cùng một bài', () async {
      for (final level in ['HSK1', 'HSK2']) {
        final events = [placement(level)];
        final map = await FakePathRepository(_TestLessonRepository(lessons), events).loadPath();
        expect(map.nextNode()?.lessonCode, currentLesson(lessons, events)?.code);
      }
    });
  });

  test('bài kế tiếp đi từ HSK1 sang HSK2 và bỏ qua bài trống', () {
    expect(lessonAfter(_sampleLessons, _sampleLessons.first), isNull);
  });

  test('unknown level labels are not displayed as HSK 2', () {
    expect(lessonLevelLabel('PINYIN'), 'PINYIN');
    expect(lessonLevelLabel('HSK3'), 'HSK 3');
  });

  test('lessons outside the HSK1/HSK2 chain remain unlocked', () {
    final state = buildLessonProgress(_sampleLessons, const []);

    expect(state['hsk3-numbers-01']?.unlocked, isTrue);
  });

  Widget app(String initialLocation, {bool eventsLoading = false}) {
    router = GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(path: '/lessons', builder: (_, _) => const LessonListScreen()),
        GoRoute(
          path: '/lessons/:id',
          builder: (_, state) => LessonDetailScreen(
            lessonId: int.parse(state.pathParameters['id']!),
          ),
        ),
        GoRoute(
          path: '/lessons/:id/words/:code',
          builder: (_, state) => WordDetailScreen(
            lessonId: int.parse(state.pathParameters['id']!),
            wordCode: state.pathParameters['code']!,
          ),
        ),
        GoRoute(
          path: '/lessons/:id/practice',
          builder: (_, state) => LessonPracticeScreen(
            lessonId: int.parse(state.pathParameters['id']!),
          ),
        ),
      ],
    );
    return ProviderScope(
      overrides: [
        lessonRepositoryProvider.overrideWithValue(lessons),
        progressServiceProvider.overrideWithValue(progress),
        srsServiceProvider.overrideWithValue(srs),
        ttsServiceProvider.overrideWithValue(tts),
        if (eventsLoading)
          learningEventsProvider.overrideWith(
            (ref) => const Stream<List<LearningEvent>>.empty(),
          ),
      ],
      child: MaterialApp.router(routerConfig: router!),
    );
  }

  testWidgets(
    'lọc danh sách theo HSK và chủ đề, hiển thị sao và trạng thái mở khóa',
    (tester) async {
      await progress.record(
        LearningEvent(
          type: LearningEventType.lessonCompleted,
          refId: 'hsk1-greetings-01',
          score: 90,
        ),
      );
      await tester.pumpWidget(app('/lessons'));
      await tester.pumpAndSettle();

      expect(find.text('Chào hỏi cơ bản'), findsOneWidget);
      expect(find.text('Du lịch cơ bản'), findsNothing);
      expect(find.text('90 điểm'), findsOneWidget);

      await tester.tap(find.byKey(const Key('lesson-level-HSK2')));
      await tester.pumpAndSettle();
      expect(find.text('Du lịch cơ bản'), findsOneWidget);
      expect(find.text('Hoàn thành bài trước để mở khóa'), findsNothing);

      await tester.tap(find.byKey(const Key('lesson-level-HSK1')));
      await tester.pumpAndSettle();
      expect(find.text('Gia đình cơ bản'), findsOneWidget);
      expect(find.text('Hoàn thành bài trước để mở khóa'), findsNothing);

      await tester.tap(find.byKey(const Key('lesson-level-all')));
      await tester.pumpAndSettle();
      expect(find.text('Chào hỏi cơ bản'), findsOneWidget);
      expect(find.text('Gia đình cơ bản'), findsOneWidget);
      expect(find.text('Du lịch cơ bản'), findsOneWidget);

      await tester.tap(find.text('Du lịch'));
      await tester.pumpAndSettle();
      expect(find.text('Du lịch cơ bản'), findsOneWidget);
      expect(find.text('Chào hỏi cơ bản'), findsNothing);
    },
  );

  testWidgets('lesson list stays visible while progress events are loading', (
    tester,
  ) async {
    await tester.pumpWidget(app('/lessons', eventsLoading: true));
    for (var frame = 0; frame < 5; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }

    expect(find.byKey(const Key('lesson-level-HSK1')), findsOneWidget);
    expect(find.text('Chào hỏi cơ bản'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.text('Hoàn thành bài trước để mở khóa'),
      findsAtLeastNWidgets(1),
    );
  });

  testWidgets('màn chi tiết mở thẻ từ và đọc phát âm mẫu', (tester) async {
    await tester.pumpWidget(app('/lessons/1'));
    await tester.pumpAndSettle();

    expect(find.text('Ngữ pháp chính'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Bắt đầu luyện tập'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Bắt đầu luyện tập'), findsOneWidget);
    expect(find.text('Trò chuyện cùng AI'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, 1000));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();

    expect(find.text('Âm Hán Việt: nhĩ hảo'), findsOneWidget);
    expect(find.text('Xin chào!'), findsOneWidget);
    await tester.tap(find.byTooltip('Nghe phát âm mẫu'));
    await tester.pumpAndSettle();
    expect(tts.spoken, ['你好']);
  });

  testWidgets('locked lesson detail cannot be opened through a direct route', (
    tester,
  ) async {
    await tester.pumpWidget(app('/lessons/2'));
    await tester.pumpAndSettle();

    expect(find.text('Bài học đang bị khóa'), findsOneWidget);
  });

  testWidgets('locked practice cannot be opened through a direct route', (
    tester,
  ) async {
    await tester.pumpWidget(app('/lessons/3/practice'));
    await tester.pumpAndSettle();
    expect(find.text('Bài học đang bị khóa'), findsOneWidget);
    expect(find.text('Bài học chưa có từ vựng'), findsNothing);
  });

  testWidgets('hoàn thành luyện tập thêm từ vào SRS và ghi lesson_completed', (
    tester,
  ) async {
    await tester.pumpWidget(app('/lessons/1/practice'));
    await tester.pumpAndSettle();

    for (final (index, answer) in ['xin chào', 'bạn', 'tôi'].indexed) {
      await tester.tap(find.text(answer));
      await tester.pumpAndSettle();
      final action = index == 2 ? 'Hoàn tất bài học' : 'Câu tiếp theo';
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }

    expect(find.text('Đã hoàn thành bài học'), findsOneWidget);
    expect(srs.addedWords.map((word) => word.code), ['ni-hao', 'ni', 'wo']);
    expect(progress.recordedEvents, hasLength(1));
    final event = progress.recordedEvents.single;
    expect(event.type, LearningEventType.lessonCompleted);
    expect(event.refId, 'hsk1-greetings-01');
    expect(event.score, 100);
    expect(event.xp, 20);

    await tester.tap(find.text('Quay lại bài học'));
    await tester.pumpAndSettle();
    expect(find.text('Đã hoàn thành bài học'), findsNothing);
  });

  testWidgets('retries do not add lesson words to SRS twice', (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    progress.failNextRecord = true;
    await tester.pumpWidget(app('/lessons/1/practice'));
    await tester.pumpAndSettle();

    for (final (index, answer) in ['xin chào', 'bạn', 'tôi'].indexed) {
      await tester.tap(find.text(answer));
      await tester.pumpAndSettle();
      final action = index == 2 ? 'Hoàn tất bài học' : 'Câu tiếp theo';
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }

    expect(srs.addedWords, hasLength(3));
    expect(find.textContaining('Không lưu được kết quả'), findsOneWidget);

    await tester.ensureVisible(find.text('Hoàn tất bài học'));
    await tester.tap(find.text('Hoàn tất bài học'));
    await tester.pumpAndSettle();

    expect(srs.addedWords, hasLength(3));
    expect(progress.recordedEvents, hasLength(1));
  });

  testWidgets(
    'keeps first-pass XP through a retry while server history is incomplete',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      progress.historyComplete = false;
      progress.failNextRecord = true;
      await tester.pumpWidget(app('/lessons/1/practice'));
      await tester.pumpAndSettle();

      for (final (index, answer) in ['xin chào', 'bạn', 'tôi'].indexed) {
        await tester.tap(find.text(answer));
        await tester.pumpAndSettle();
        final action = index == 2 ? 'Hoàn tất bài học' : 'Câu tiếp theo';
        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
      }

      expect(find.textContaining('Không lưu được kết quả'), findsOneWidget);
      await tester.ensureVisible(find.text('Hoàn tất bài học'));
      await tester.tap(find.text('Hoàn tất bài học'));
      await tester.pumpAndSettle();

      expect(progress.recordedEvents.single.xp, 20);
    },
  );

  testWidgets('quiz is blocked when an answer has no distractor', (
    tester,
  ) async {
    await tester.pumpWidget(app('/lessons/4/practice'));
    await tester.pumpAndSettle();

    expect(find.text('Chưa đủ đáp án để luyện tập'), findsOneWidget);
    expect(find.text('Chọn nghĩa tiếng Việt'), findsNothing);
  });

  testWidgets('does not show duplicate XP for a locally known passed lesson', (
    tester,
  ) async {
    await progress.record(
      LearningEvent(
        type: LearningEventType.lessonCompleted,
        refId: 'hsk1-greetings-01',
        score: 80,
        xp: 20,
      ),
    );
    await tester.pumpWidget(app('/lessons/1/practice'));
    await tester.pumpAndSettle();

    for (final (index, answer) in ['xin chào', 'bạn', 'tôi'].indexed) {
      await tester.tap(find.text(answer));
      await tester.pumpAndSettle();
      final action = index == 2 ? 'Hoàn tất bài học' : 'Câu tiếp theo';
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }

    expect(progress.recordedEvents.last.score, 100);
    expect(progress.recordedEvents.last.xp, 0);
  });

  testWidgets('a failed attempt grants no lesson XP', (tester) async {
    await tester.pumpWidget(app('/lessons/1/practice'));
    await tester.pumpAndSettle();

    for (final (index, answer) in ['bạn', 'xin chào', 'xin chào'].indexed) {
      await tester.tap(find.text(answer));
      await tester.pumpAndSettle();
      final action = index == 2 ? 'Hoàn tất bài học' : 'Câu tiếp theo';
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }

    expect(progress.recordedEvents.last.score, 0);
    expect(progress.recordedEvents.last.xp, 0);

    // Chưa đạt: nói rõ và cho làm lại, không báo "đã hoàn thành".
    expect(find.text('Chưa đạt, thử lại nhé'), findsOneWidget);
    expect(find.text('Đã hoàn thành bài học'), findsNothing);
    expect(find.text('Trò chuyện cùng AI'), findsNothing);
    await tester.tap(find.text('Làm lại'));
    await tester.pumpAndSettle();
    expect(find.text('Câu 1 / 3'), findsOneWidget);
  });
}

final _sampleLessons = [
  Lesson(
    id: 1,
    code: 'hsk1-greetings-01',
    level: 'HSK1',
    order: 1,
    title: 'Chào hỏi cơ bản',
    topic: 'chào hỏi',
    description: 'Lời chào thông dụng.',
    words: const [
      Word(
        code: 'ni-hao',
        hanzi: '你好',
        pinyin: 'nǐ hǎo',
        hanViet: 'nhĩ hảo',
        meaningVi: 'xin chào',
        lessonCode: 'hsk1-greetings-01',
        example: WordExample(
          hanzi: '你好！',
          pinyin: 'Nǐ hǎo!',
          meaningVi: 'Xin chào!',
        ),
      ),
      Word(
        code: 'ni',
        hanzi: '你',
        pinyin: 'nǐ',
        hanViet: 'nhĩ',
        meaningVi: 'bạn',
        lessonCode: 'hsk1-greetings-01',
      ),
      Word(
        code: 'wo',
        hanzi: '我',
        pinyin: 'wǒ',
        hanViet: 'ngã',
        meaningVi: 'tôi',
        lessonCode: 'hsk1-greetings-01',
      ),
    ],
    grammarPoints: const [
      GrammarPoint(
        id: 'gp-1',
        pattern: 'A + 好',
        explanationVi: 'Dùng làm lời chào.',
        examples: ['你好！'],
      ),
    ],
  ),
  Lesson(
    id: 2,
    code: 'hsk1-family-02',
    level: 'HSK1',
    order: 2,
    title: 'Gia đình cơ bản',
    topic: 'gia đình',
    words: const [],
  ),
  Lesson(
    id: 3,
    code: 'hsk2-travel-01',
    level: 'HSK2',
    order: 1,
    title: 'Du lịch cơ bản',
    topic: 'du lịch',
    words: const [],
  ),
  Lesson(
    id: 4,
    code: 'hsk3-numbers-01',
    level: 'HSK3',
    order: 1,
    title: 'Số đếm HSK 3',
    topic: 'số đếm',
    words: const [
      Word(
        code: 'shuzi',
        hanzi: '数字',
        pinyin: 'shù zì',
        hanViet: 'số tự',
        meaningVi: 'con số',
        lessonCode: 'hsk3-numbers-01',
      ),
    ],
  ),
];

class _TestLessonRepository implements LessonRepository {
  final List<Lesson> items;

  _TestLessonRepository(this.items);

  @override
  Future<List<Lesson>> lessons() async => items;

  @override
  Future<Lesson?> lessonById(int id) async {
    for (final lesson in items) {
      if (lesson.id == id) return lesson;
    }
    return null;
  }

  @override
  Future<Lesson?> lessonByCode(String code) async {
    for (final lesson in items) {
      if (lesson.code == code) return lesson;
    }
    return null;
  }
}

class _RecordingProgressService implements ProgressService {
  final _events = <LearningEvent>[];
  final _changes = StreamController<List<LearningEvent>>.broadcast();
  final recordedEvents = <LearningEvent>[];
  bool failNextRecord = false;
  bool historyComplete = true;

  @override
  List<LearningEvent> get events => List.unmodifiable(_events);

  @override
  bool get hasCompleteServerHistory => historyComplete;

  @override
  void resetServerHistory() {}

  @override
  Stream<List<LearningEvent>> get changes => _changes.stream;

  @override
  Future<void> record(LearningEvent event) async {
    if (failNextRecord) {
      failNextRecord = false;
      throw Exception('temporary save failure');
    }
    recordedEvents.add(event);
    _events.add(event);
    _changes.add(events);
  }

  @override
  Future<void> addAll(
    Iterable<LearningEvent> events, {
    bool sync = false,
  }) async {
    _events.addAll(events);
    _changes.add(this.events);
  }

  @override
  Future<int> pullFromServer({int? days, String? accountId}) async => 0;

  @override
  void clearLocal() {
    _events.clear();
    _changes.add(events);
  }

  void dispose() => _changes.close();
}

class _RecordingSrsService implements SrsService {
  final addedWords = <Word>[];

  @override
  Stream<int> get dueCountChanges => const Stream<int>.empty();

  @override
  Future<void> addWords(Iterable<Word> words) async => addedWords.addAll(words);

  @override
  Future<int> dueCount() async => 0;

  @override
  Future<List<SrsCard>> dueCards({int limit = 20}) async => const [];

  @override
  Future<List<Word>> dueWords({int limit = 20}) async => const [];

  @override
  Future<SrsCard> reviewCard({
    required String cardId,
    required int quality,
  }) async => throw UnsupportedError('Review is not used in lesson tests.');
}

class _RecordingTtsService implements TtsService {
  final spoken = <String>[];

  @override
  Future<void> initialize() async {}

  @override
  Future<void> speak(String text, {bool slow = false}) async =>
      spoken.add(text);

  @override
  Future<void> stop() async {}
}
