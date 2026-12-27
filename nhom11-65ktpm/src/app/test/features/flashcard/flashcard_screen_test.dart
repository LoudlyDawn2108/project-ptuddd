import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chailish/core/contracts/models/learning_event.dart';
import 'package:chailish/core/contracts/models/lesson.dart';
import 'package:chailish/core/contracts/models/srs_card.dart';
import 'package:chailish/core/contracts/outbox.dart';
import 'package:chailish/core/contracts/progress_service.dart';
import 'package:chailish/core/contracts/speech_services.dart';
import 'package:chailish/core/contracts/srs_service.dart';
import 'package:chailish/core/widgets/glass.dart';
import 'package:chailish/features/flashcard/data/local_srs_service.dart';
import 'package:chailish/features/flashcard/data/srs_card_store.dart';
import 'package:chailish/features/flashcard/presentation/flashcard_providers.dart';
import 'package:chailish/features/flashcard/presentation/screens/flashcard_screen.dart';

void main() {
  const word = Word(
    code: 'ni-hao',
    hanzi: '你好',
    pinyin: 'nǐ hǎo',
    meaningVi: 'xin chào',
    lessonCode: 'hsk1-greetings-01',
  );
  const distractor = Word(
    code: 'xie-xie',
    hanzi: '谢谢',
    pinyin: 'xièxie',
    meaningVi: 'cảm ơn',
    lessonCode: 'hsk1-greetings-01',
  );

  testWidgets('flips a meaning card and records a rating', (tester) async {
    final harness = _Harness();
    final card = SrsCard.newForWord(word, SrsCardType.hanziMeaning);
    await harness.store.put(card);
    await _mount(tester, harness);

    expect(find.text('你好'), findsOneWidget);
    await tester.tap(find.text('Chạm để lật thẻ'));
    await tester.pumpAndSettle();
    expect(find.text('xin chào'), findsOneWidget);

    await tester.tap(find.text('Tốt · 4'));
    await tester.pumpAndSettle();
    expect(harness.progress.events.single.type, LearningEventType.srsReview);
    expect(harness.progress.events.single.data?['quality'], 4);
    expect(find.text('Bạn đã ôn xong hôm nay!'), findsOneWidget);
    harness.dispose();
  });

  testWidgets('plays the audio prompt and allows selecting a Hanzi answer', (
    tester,
  ) async {
    final harness = _Harness();
    harness.wordChoices.addAll([
      word,
      distractor,
      const Word(
        code: 'zaijian',
        hanzi: '再见',
        pinyin: 'zàijiàn',
        meaningVi: 'tạm biệt',
        lessonCode: 'hsk1-greetings-01',
      ),
      const Word(
        code: 'qingwen',
        hanzi: '请问',
        pinyin: 'qǐngwèn',
        meaningVi: 'xin hỏi',
        lessonCode: 'hsk1-greetings-01',
      ),
      const Word(
        code: 'duibuqi',
        hanzi: '对不起',
        pinyin: 'duìbuqǐ',
        meaningVi: 'xin lỗi',
        lessonCode: 'hsk1-greetings-01',
      ),
      const Word(
        code: 'meiguanxi',
        hanzi: '没关系',
        pinyin: 'méiguānxi',
        meaningVi: 'không sao',
        lessonCode: 'hsk1-greetings-01',
      ),
    ]);
    await harness.store.put(SrsCard.newForWord(word, SrsCardType.audioHanzi));
    await harness.store.put(
      SrsCard.newForWord(distractor, SrsCardType.audioHanzi),
    );
    await _mount(tester, harness);

    await tester.tap(find.text('Nghe phát âm'));
    await tester.pump();
    expect(harness.tts.spoken, ['你好']);

    final options = find.byWidgetPredicate((widget) {
      final key = widget.key;
      return key is ValueKey<String> &&
          key.value.startsWith('flashcard-option-');
    });
    expect(options, findsNWidgets(4));
    expect(
      find.byKey(ValueKey('flashcard-option-${word.key}')),
      findsOneWidget,
    );
    await tester.tap(find.text('你好'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Tốt · 4'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Tốt · 4'), findsOneWidget);
    harness.dispose();
  });

  testWidgets('shows a spinner and no audio choices while words are loading', (
    tester,
  ) async {
    final harness = _Harness();
    await harness.store.put(_audioCard(word, 'loading-audio-card'));
    final pendingChoices = Completer<List<Word>>();

    await _mount(
      tester,
      harness,
      wordChoicesFuture: pendingChoices.future,
      settle: false,
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Nghe phát âm'), findsNothing);
    expect(find.byKey(ValueKey('flashcard-option-${word.key}')), findsNothing);
    expect(find.text('Dễ · 5'), findsNothing);

    pendingChoices.complete([word, distractor]);
    await tester.pumpAndSettle();
    expect(find.text('Nghe phát âm'), findsOneWidget);
    expect(
      find.byKey(ValueKey('flashcard-option-${word.key}')),
      findsOneWidget,
    );
    harness.dispose();
  });

  testWidgets('shuffles distractors before limiting audio choices', (
    tester,
  ) async {
    final candidates = [
      word,
      distractor,
      for (var index = 0; index < 8; index++)
        Word(
          code: 'candidate-$index',
          hanzi: '词$index',
          pinyin: 'ci2',
          meaningVi: 'từ $index',
          lessonCode: 'hsk1-greetings-01',
        ),
    ];
    final visibleSets = <String>{};

    for (var index = 0; index < 8; index++) {
      final harness = _Harness()..wordChoices.addAll(candidates);
      await harness.store.put(_audioCard(word, 'seeded-audio-card-$index'));
      await _mount(tester, harness);

      final visibleKeys = [
        for (final candidate in candidates)
          if (find
              .byKey(ValueKey('flashcard-option-${candidate.key}'))
              .evaluate()
              .isNotEmpty)
            candidate.key,
      ]..sort();
      expect(visibleKeys, hasLength(4));
      expect(visibleKeys, contains(word.key));
      visibleSets.add(visibleKeys.join('|'));
      harness.dispose();
    }

    expect(visibleSets.length, greaterThan(1));
  });

  testWidgets('does not allow easy ratings after a wrong audio answer', (
    tester,
  ) async {
    final harness = _Harness()..wordChoices.addAll([word, distractor]);
    await harness.store.put(_audioCard(word, 'wrong-audio-card'));
    await _mount(tester, harness);

    await tester.tap(find.text(distractor.hanzi));
    await tester.pumpAndSettle();
    await _expectHighRatingsDisabled(tester);
    await tester.tap(find.text('Khó · 2–3'));
    await tester.pumpAndSettle();
    expect(harness.progress.events.single.data?['quality'], 2);
    harness.dispose();
  });

  testWidgets('does not allow easy ratings after a wrong pinyin answer', (
    tester,
  ) async {
    final harness = _Harness();
    await harness.store.put(SrsCard.newForWord(word, SrsCardType.pinyinWrite));
    await _mount(tester, harness);

    await tester.enterText(find.byType(TextField), distractor.hanzi);
    await tester.tap(find.text('Kiểm tra'));
    await tester.pumpAndSettle();
    await _expectHighRatingsDisabled(tester);
    await tester.tap(find.text('Khó · 2–3'));
    await tester.pumpAndSettle();
    expect(harness.progress.events.single.data?['quality'], 2);
    harness.dispose();
  });

  testWidgets('refreshes cards after a lesson adds new words', (tester) async {
    final harness = _Harness();
    await _mount(tester, harness);

    expect(find.text('Bạn đã ôn xong hôm nay!'), findsOneWidget);
    await harness.service.addWords([word]);
    await tester.pumpAndSettle();

    expect(find.text('你好'), findsOneWidget);
    harness.dispose();
  });

  testWidgets('checks a typed Hanzi answer for the pinyin card', (
    tester,
  ) async {
    final harness = _Harness();
    await harness.store.put(SrsCard.newForWord(word, SrsCardType.pinyinWrite));
    await _mount(tester, harness);

    await tester.enterText(find.byType(TextField), '你好');
    await tester.tap(find.text('Kiểm tra'));
    await tester.pumpAndSettle();

    expect(find.text('Chính xác · 你好'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Dễ · 5'),
      120,
      scrollable: find
          .descendant(
            of: find.byType(FlashcardScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Dễ · 5'), findsOneWidget);
    harness.dispose();
  });
}

Future<void> _mount(
  WidgetTester tester,
  _Harness harness, {
  Future<List<Word>>? wordChoicesFuture,
  bool settle = true,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        srsServiceProvider.overrideWithValue(harness.service),
        ttsServiceProvider.overrideWithValue(harness.tts),
        flashcardWordChoicesProvider.overrideWith((ref) {
          return wordChoicesFuture ?? Future.value(harness.wordChoices);
        }),
      ],
      child: const MaterialApp(home: FlashcardScreen()),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

SrsCard _audioCard(Word target, String id) {
  final now = DateTime(2026, 1, 1);
  return SrsCard(
    id: id,
    word: target,
    cardType: SrsCardType.audioHanzi,
    easeFactor: 2.5,
    intervalDays: 0,
    repetitions: 0,
    lapses: 0,
    dueAt: now,
    lastReviewedAt: null,
    updatedAt: now,
  );
}

Future<void> _expectHighRatingsDisabled(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.text('Dễ · 5'),
    120,
    scrollable: find
        .descendant(
          of: find.byType(FlashcardScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  for (final label in ['Tốt · 4', 'Dễ · 5']) {
    final button = tester.widget<GlassButton>(
      find.widgetWithText(GlassButton, label),
    );
    expect(button.onPressed, isNull, reason: '$label must be disabled');
  }
  final hardButton = tester.widget<GlassButton>(
    find.widgetWithText(GlassButton, 'Khó · 2–3'),
  );
  expect(hardButton.onPressed, isNotNull);
}

class _Harness {
  final store = MemorySrsCardStore();
  final outbox = _TestOutbox();
  final progress = _TestProgress();
  final tts = _TestTts();
  final wordChoices = <Word>[];
  late final service = LocalSrsService(store, outbox, progress);

  void dispose() {
    service.dispose();
    outbox.dispose();
    progress.dispose();
  }
}

class _TestOutbox implements Outbox {
  final _changes = StreamController<int>.broadcast();

  @override
  Stream<int> get pendingChanges => _changes.stream;

  @override
  Future<void> enqueue(OutboxItem item) async {}

  @override
  Future<void> flush() async {}

  @override
  Future<int> pendingCount() async => 0;

  void dispose() => _changes.close();
}

class _TestProgress implements ProgressService {
  final _events = <LearningEvent>[];
  final _changes = StreamController<List<LearningEvent>>.broadcast();

  @override
  bool get hasCompleteServerHistory => false;

  @override
  void resetServerHistory() {}

  @override
  List<LearningEvent> get events => List.unmodifiable(_events);

  @override
  Stream<List<LearningEvent>> get changes => _changes.stream;

  @override
  Future<void> record(LearningEvent event) async {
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

class _TestTts implements TtsService {
  final spoken = <String>[];

  @override
  Future<void> initialize() async {}

  @override
  Future<void> speak(String text, {bool slow = false}) async {
    spoken.add(text);
  }

  @override
  Future<void> stop() async {}
}
