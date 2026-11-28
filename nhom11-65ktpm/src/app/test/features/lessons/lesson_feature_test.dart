import 'dart:async';

import 'package:chailish/core/contracts/lesson_repository.dart';
import 'package:chailish/core/contracts/models/learning_event.dart';
import 'package:chailish/core/contracts/models/lesson.dart';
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
    expect(state['hsk2-travel-01']?.unlocked, isFalse);
  });

  Widget app(String initialLocation) {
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
      expect(find.text('Hoàn thành bài trước để mở khóa'), findsOneWidget);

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

  @override
  List<LearningEvent> get events => List.unmodifiable(_events);

  @override
  Stream<List<LearningEvent>> get changes => _changes.stream;

  @override
  Future<void> record(LearningEvent event) async {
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
  Future<int> pullFromServer({int days = 90}) async => 0;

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
  Future<void> addWords(Iterable<Word> words) async => addedWords.addAll(words);

  @override
  Future<int> dueCount() async => 0;

  @override
  Future<List<Word>> dueWords({int limit = 20}) async => const [];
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
