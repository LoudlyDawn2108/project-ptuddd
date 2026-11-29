import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:chailish/core/contracts/lesson_repository.dart';
import 'package:chailish/core/contracts/models/learning_event.dart';
import 'package:chailish/core/contracts/models/lesson.dart';
import 'package:chailish/core/contracts/models/srs_card.dart';
import 'package:chailish/core/contracts/outbox.dart';
import 'package:chailish/core/contracts/progress_service.dart';
import 'package:chailish/core/contracts/srs_service.dart';
import 'package:chailish/features/flashcard/data/local_srs_service.dart';
import 'package:chailish/features/flashcard/data/srs_card_store.dart';

void main() {
  const word = Word(
    code: 'ni',
    hanzi: '你',
    pinyin: 'nǐ',
    meaningVi: 'bạn',
    lessonCode: 'hsk1-greetings-01',
  );
  const secondWord = Word(
    code: 'xie-xie',
    hanzi: '谢谢',
    pinyin: 'xièxie',
    meaningVi: 'cảm ơn',
    lessonCode: 'hsk1-greetings-01',
  );

  late _RecordingOutbox outbox;
  late _RecordingProgress progress;
  late MemorySrsCardStore store;
  late LocalSrsService service;

  setUp(() {
    outbox = _RecordingOutbox();
    progress = _RecordingProgress();
    store = MemorySrsCardStore();
    service = LocalSrsService(store, outbox, progress);
  });

  tearDown(() {
    service.dispose();
    outbox.dispose();
    progress.dispose();
  });

  test('adds three distinct card modes once for each learned word', () async {
    await service.addWords([word, word]);
    expect(await service.dueCount(), 3);
    expect(
      (await service.dueCards()).map((card) => card.cardType),
      containsAll(SrsCardType.values),
    );
    expect(await service.dueWords(), [word]);
  });

  test('dueWords limit counts unique words rather than card modes', () async {
    await service.addWords([word, secondWord]);

    expect(await service.dueWords(limit: 2), [word, secondWord]);
  });

  test('emits updated due count when words are added', () async {
    final nextCount = service.dueCountChanges.first;
    await service.addWords([word]);

    expect(await nextCount, 3);
  });

  test('review updates schedule and queues card plus learning event', () async {
    await service.addWords([word]);
    final card = (await service.dueCards()).first;

    final updated = await service.reviewCard(cardId: card.id, quality: 1);

    expect(updated.repetitions, 0);
    expect(updated.intervalDays, 1);
    expect(updated.lapses, 1);
    expect(await service.dueCount(), 2);
    expect(outbox.items.single.kind, 'srs_card');
    expect(outbox.items.single.id, card.id);
    expect(outbox.items.single.payload['word_key'], word.key);
    expect(progress.events.single.type, LearningEventType.srsReview);
    expect(progress.events.single.refId, word.key);
    expect(progress.events.single.xp, 1);
    expect(progress.events.single.data, {
      'quality': 1,
      'card_type': card.cardType.wire,
    });
  });

  test('keeps the card due when enqueue fails', () async {
    await service.addWords([word]);
    final card = (await service.dueCards()).first;
    outbox.failEnqueue = true;

    await expectLater(
      service.reviewCard(cardId: card.id, quality: 4),
      throwsStateError,
    );

    final stored = await store.get(card.id);
    expect(stored?.dueAt, card.dueAt);
    expect(stored?.intervalDays, card.intervalDays);
    expect(progress.events, isEmpty);
    expect(await service.dueCount(), 3);
  });

  test('keeps the card due when recording progress fails', () async {
    await service.addWords([word]);
    final card = (await service.dueCards()).first;
    progress.failRecord = true;

    await expectLater(
      service.reviewCard(cardId: card.id, quality: 4),
      throwsStateError,
    );

    final stored = await store.get(card.id);
    expect(stored?.dueAt, card.dueAt);
    expect(stored?.intervalDays, card.intervalDays);
    expect(progress.events, isEmpty);
    expect(outbox.items.single.kind, 'srs_card');
    expect(await service.dueCount(), 3);
  });

  test('fake review failure is returned as a Future error', () async {
    final fake = FakeSrsService(_EmptyLessonRepository());
    addTearDown(fake.dispose);

    final result = fake.reviewCard(cardId: 'fake', quality: 4);

    expect(result, isA<Future<SrsCard>>());
    await expectLater(result, throwsUnsupportedError);
  });

  test('rejects invalid review quality and unknown card id', () async {
    await service.addWords([word]);
    final card = (await service.dueCards()).first;

    await expectLater(
      service.reviewCard(cardId: card.id, quality: 6),
      throwsRangeError,
    );
    await expectLater(
      service.reviewCard(cardId: 'missing', quality: 4),
      throwsStateError,
    );
  });
}

class _RecordingOutbox implements Outbox {
  final items = <OutboxItem>[];
  final _changes = StreamController<int>.broadcast();
  bool failEnqueue = false;

  @override
  Stream<int> get pendingChanges => _changes.stream;

  @override
  Future<void> enqueue(OutboxItem item) async {
    if (failEnqueue) throw StateError('enqueue failed');
    items.add(item);
  }

  @override
  Future<void> flush() async {}

  @override
  Future<int> pendingCount() async => items.length;

  void dispose() => _changes.close();
}

class _RecordingProgress implements ProgressService {
  final _events = <LearningEvent>[];
  final _changes = StreamController<List<LearningEvent>>.broadcast();
  bool failRecord = false;

  List<LearningEvent> get eventsList => List.unmodifiable(_events);

  @override
  List<LearningEvent> get events => eventsList;

  @override
  Stream<List<LearningEvent>> get changes => _changes.stream;

  @override
  Future<void> record(LearningEvent event) async {
    if (failRecord) throw StateError('record failed');
    _events.add(event);
    _changes.add(eventsList);
  }

  @override
  Future<void> addAll(
    Iterable<LearningEvent> items, {
    bool sync = false,
  }) async {
    _events.addAll(items);
    _changes.add(eventsList);
  }

  @override
  Future<int> pullFromServer({int days = 90}) async => 0;

  @override
  void clearLocal() {
    _events.clear();
    _changes.add(eventsList);
  }

  void dispose() => _changes.close();
}

class _EmptyLessonRepository implements LessonRepository {
  @override
  Future<List<Lesson>> lessons() async => [];

  @override
  Future<Lesson?> lessonById(int id) async => null;

  @override
  Future<Lesson?> lessonByCode(String code) async => null;
}
