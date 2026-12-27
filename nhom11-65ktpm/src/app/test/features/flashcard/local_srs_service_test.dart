import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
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
  late SrsCardStore store;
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

  test('số thẻ đến hạn không bị giới hạn ở 20', () async {
    await service.addWords([
      for (var i = 0; i < 10; i++)
        Word(code: 'w$i', hanzi: '字$i', pinyin: 'zì', meaningVi: 'chữ $i', lessonCode: 'l'),
    ]);
    expect(await service.dueCount(), 30);
    expect(await service.dueCards(), hasLength(20));
  });

  test('lượt ôn có thời lượng để tính vào mục tiêu phút học', () async {
    await service.addWords([word]);
    final card = (await service.dueCards()).first;
    await service.reviewCard(cardId: card.id, quality: 4);
    expect(progress.events.single.durationSec, inInclusiveRange(1, 60));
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

  test('does not record XP if persisting the reviewed card fails', () async {
    final failingStore = _FailOnNextPutStore();
    final failingService = LocalSrsService(failingStore, outbox, progress);
    addTearDown(failingService.dispose);
    await failingService.addWords([word]);
    final card = (await failingService.dueCards()).first;
    failingStore.failNextPut = true;

    await expectLater(
      failingService.reviewCard(cardId: card.id, quality: 4),
      throwsStateError,
    );

    expect(await failingStore.get(card.id), card);
    expect(outbox.items, isEmpty);
    expect(progress.events, isEmpty);
  });

  test(
    'does not emit due count if the service closes while counting',
    () async {
      final deferredStore = _DeferredAllStore();
      final deferredService = LocalSrsService(deferredStore, outbox, progress);
      final adding = deferredService.addWords([word]);

      await deferredStore.allRequested.future;
      deferredService.dispose();
      await deferredStore.completeAll();
      await expectLater(adding, completes);
    },
  );

  test('fake service does not emit after closing during addWords', () async {
    final lessons = _DeferredLessonRepository();
    final fake = FakeSrsService(lessons);
    final adding = fake.addWords([word]);

    await lessons.requested.future;
    fake.dispose();
    lessons.complete([]);
    await expectLater(adding, completes);
  });

  test(
    'due count stream subscribes before awaiting its initial count',
    () async {
      final fake = _DelayedCountSrsService();
      final container = ProviderContainer(
        overrides: [srsServiceProvider.overrideWithValue(fake)],
      );
      final values = <int>[];
      final subscription = container.listen(srsDueCountProvider, (_, next) {
        next.whenData(values.add);
      });

      await fake.countRequested.future;
      fake.emit(5);
      fake.completeCount(3);
      await pumpEventQueue();

      expect(values, [3, 5]);
      subscription.close();
      container.dispose();
      await fake.dispose();
    },
  );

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

  @override
  bool get hasCompleteServerHistory => false;

  @override
  void resetServerHistory() {}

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
  Future<int> pullFromServer({int? days, String? accountId}) async => 0;

  @override
  void clearLocal() {
    _events.clear();
    _changes.add(eventsList);
  }

  void dispose() => _changes.close();
}

class _FailOnNextPutStore implements SrsCardStore {
  final _inner = MemorySrsCardStore();
  bool failNextPut = false;

  @override
  Future<SrsCard?> get(String id) => _inner.get(id);

  @override
  Future<SrsCard?> getByWordAndType(String wordKey, SrsCardType type) =>
      _inner.getByWordAndType(wordKey, type);

  @override
  Future<List<SrsCard>> all() => _inner.all();

  @override
  Future<void> put(SrsCard card) async {
    if (failNextPut) {
      failNextPut = false;
      throw StateError('store failed');
    }
    await _inner.put(card);
  }
}

class _DeferredAllStore implements SrsCardStore {
  final _inner = MemorySrsCardStore();
  final allRequested = Completer<void>();
  final _pendingAll = Completer<List<SrsCard>>();

  @override
  Future<SrsCard?> get(String id) => _inner.get(id);

  @override
  Future<SrsCard?> getByWordAndType(String wordKey, SrsCardType type) =>
      _inner.getByWordAndType(wordKey, type);

  @override
  Future<List<SrsCard>> all() {
    if (!allRequested.isCompleted) allRequested.complete();
    return _pendingAll.future;
  }

  @override
  Future<void> put(SrsCard card) => _inner.put(card);

  Future<void> completeAll() async {
    _pendingAll.complete(await _inner.all());
  }
}

class _DeferredLessonRepository implements LessonRepository {
  final requested = Completer<void>();
  final _lessons = Completer<List<Lesson>>();

  void complete(List<Lesson> lessons) => _lessons.complete(lessons);

  @override
  Future<List<Lesson>> lessons() {
    if (!requested.isCompleted) requested.complete();
    return _lessons.future;
  }

  @override
  Future<Lesson?> lessonById(int id) async => null;

  @override
  Future<Lesson?> lessonByCode(String code) async => null;
}

class _DelayedCountSrsService implements SrsService {
  final countRequested = Completer<void>();
  final _initialCount = Completer<int>();
  final _changes = StreamController<int>.broadcast();

  void emit(int value) => _changes.add(value);
  void completeCount(int value) => _initialCount.complete(value);

  @override
  Stream<int> get dueCountChanges => _changes.stream;

  @override
  Future<int> dueCount() {
    if (!countRequested.isCompleted) countRequested.complete();
    return _initialCount.future;
  }

  @override
  Future<List<Word>> dueWords({int limit = 20}) async =>
      throw UnimplementedError();

  @override
  Future<List<SrsCard>> dueCards({int limit = 20}) async =>
      throw UnimplementedError();

  @override
  Future<void> addWords(Iterable<Word> words) async =>
      throw UnimplementedError();

  @override
  Future<SrsCard> reviewCard({
    required String cardId,
    required int quality,
  }) async => throw UnimplementedError();

  Future<void> dispose() => _changes.close();
}

class _EmptyLessonRepository implements LessonRepository {
  @override
  Future<List<Lesson>> lessons() async => [];

  @override
  Future<Lesson?> lessonById(int id) async => null;

  @override
  Future<Lesson?> lessonByCode(String code) async => null;
}
