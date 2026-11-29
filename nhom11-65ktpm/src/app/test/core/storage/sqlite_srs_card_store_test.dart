import 'dart:async';
import 'dart:io';

import 'package:chailish/core/contracts/models/learning_event.dart';
import 'package:chailish/core/contracts/models/lesson.dart';
import 'package:chailish/core/contracts/models/srs_card.dart';
import 'package:chailish/core/contracts/outbox.dart';
import 'package:chailish/core/contracts/progress_service.dart';
import 'package:chailish/core/storage/database_helper.dart';
import 'package:chailish/features/flashcard/data/local_srs_service.dart';
import 'package:chailish/features/flashcard/data/srs_card_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  const word = Word(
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
  );

  group('SqliteSrsCardStore', () {
    late DatabaseHelper databaseHelper;
    late SqliteSrsCardStore store;

    setUp(() {
      databaseHelper = DatabaseHelper(
        databaseOpener: () => databaseFactory.openDatabase(inMemoryDatabasePath),
      );
      store = SqliteSrsCardStore(databaseHelper);
    });

    tearDown(() async {
      await databaseHelper.close();
    });

    test('put, get, getByWordAndType, all lưu và đọc đủ mọi trường SrsCard', () async {
      final now = DateTime(2026, 11, 25, 9, 30);
      final card = SrsCard(
        id: 'card-1',
        word: word,
        cardType: SrsCardType.audioHanzi,
        easeFactor: 2.36,
        intervalDays: 6,
        repetitions: 2,
        lapses: 1,
        dueAt: now.add(const Duration(days: 6)),
        lastReviewedAt: now,
        updatedAt: now,
      );

      await store.put(card);

      final byId = await store.get('card-1');
      expect(byId, isNotNull);
      expect(byId!.id, card.id);
      expect(byId.wordKey, word.key);
      expect(byId.word.hanzi, '你好');
      expect(byId.word.hanViet, 'nhĩ hảo');
      expect(byId.word.example?.hanzi, '你好！');
      expect(byId.cardType, SrsCardType.audioHanzi);
      expect(byId.easeFactor, 2.36);
      expect(byId.intervalDays, 6);
      expect(byId.repetitions, 2);
      expect(byId.lapses, 1);
      expect(byId.dueAt, card.dueAt);
      expect(byId.lastReviewedAt, card.lastReviewedAt);
      expect(byId.updatedAt, card.updatedAt);

      final byKey = await store.getByWordAndType(
        word.key,
        SrsCardType.audioHanzi,
      );
      expect(byKey?.id, 'card-1');
      expect(
        await store.getByWordAndType(word.key, SrsCardType.pinyinWrite),
        isNull,
      );
      expect(await store.all(), hasLength(1));
    });

    test('tích hợp LocalSrsService lưu bền vững qua lần mở lại DB', () async {
      final tempDir = await Directory.systemTemp.createTemp('chailish_srs_');
      final dbPath = p.join(tempDir.path, 'srs.db');

      final outbox = _NoopOutbox();
      final progress = _NoopProgress();
      addTearDown(() {
        outbox.dispose();
        progress.dispose();
      });

      final firstHelper = DatabaseHelper(
        databaseOpener: () => databaseFactory.openDatabase(dbPath),
      );
      final firstService = LocalSrsService(
        SqliteSrsCardStore(firstHelper),
        outbox,
        progress,
      );

      await firstService.addWords([word]);
      final due = await firstService.dueCards();
      expect(due, hasLength(3));

      final reviewed = await firstService.reviewCard(
        cardId: due.first.id,
        quality: 5,
      );
      expect(reviewed.repetitions, 1);

      firstService.dispose();
      await firstHelper.close();

      final secondHelper = DatabaseHelper(
        databaseOpener: () => databaseFactory.openDatabase(dbPath),
      );
      final secondStore = SqliteSrsCardStore(secondHelper);
      final secondService = LocalSrsService(secondStore, outbox, progress);

      try {
        final storedReviewed = await secondStore.get(reviewed.id);
        expect(storedReviewed?.repetitions, 1);
        expect(storedReviewed?.intervalDays, reviewed.intervalDays);
        expect(await secondService.dueCount(), 2);
      } finally {
        secondService.dispose();
        await secondHelper.close();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });
  });
}

class _NoopOutbox implements Outbox {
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

class _NoopProgress implements ProgressService {
  final _changes = StreamController<List<LearningEvent>>.broadcast();

  @override
  bool get hasCompleteServerHistory => false;

  @override
  void resetServerHistory() {}

  @override
  List<LearningEvent> get events => const [];

  @override
  Stream<List<LearningEvent>> get changes => _changes.stream;

  @override
  Future<void> record(LearningEvent event) async {}

  @override
  Future<void> addAll(Iterable<LearningEvent> events, {bool sync = false}) async {}

  @override
  Future<int> pullFromServer({int? days, String? accountId}) async => 0;

  @override
  void clearLocal() {}

  void dispose() => _changes.close();
}
