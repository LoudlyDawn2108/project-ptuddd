import 'dart:async';
import 'dart:convert';

import 'package:chailish/core/contracts/contracts.dart';
import 'package:chailish/core/routing/app_router.dart';
import 'package:chailish/core/storage/database_helper.dart';
import 'package:chailish/core/theme/app_theme.dart';
import 'package:chailish/features/writing/data/asset_hanzi_repository.dart';
import 'package:chailish/features/writing/domain/hanzi_svg_parser.dart';
import 'package:chailish/features/writing/domain/stroke_matcher.dart';
import 'package:chailish/features/writing/presentation/painters/hanzi_canvas_painter.dart';
import 'package:chailish/features/writing/presentation/screens/writing_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _RecordingTtsService implements TtsService {
  final List<String> spoken = [];

  @override
  Future<void> initialize() async {}

  @override
  Future<void> speak(String text, {bool slow = false}) async {
    spoken.add(text);
  }

  @override
  Future<void> stop() async {}
}

class _StubPinyinService implements PinyinService {
  final Map<String, String> _map;

  _StubPinyinService(this._map);

  @override
  Future<String> toPinyin(String hanzi, {bool applySandhi = false}) async =>
      _map[hanzi] ?? '?';
}

class _RecordingProgressService implements ProgressService {
  final List<LearningEvent> recorded = [];
  final _changes = StreamController<List<LearningEvent>>.broadcast();

  @override
  List<LearningEvent> get events => List.unmodifiable(recorded.reversed);

  @override
  Stream<List<LearningEvent>> get changes => _changes.stream;

  @override
  bool get hasCompleteServerHistory => false;

  @override
  Future<void> record(LearningEvent event) async {
    recorded.add(event);
    if (!_changes.isClosed) {
      _changes.add(events);
    }
  }

  @override
  Future<int> pullFromServer({int? days, String? accountId}) async => 0;

  @override
  void resetServerHistory() {}

  @override
  Future<void> addAll(
    Iterable<LearningEvent> events, {
    bool sync = false,
  }) async {
    recorded.addAll(events);
    if (!_changes.isClosed) {
      _changes.add(this.events);
    }
  }

  @override
  void clearLocal() {
    recorded.clear();
    if (!_changes.isClosed) {
      _changes.add(const []);
    }
  }

  void dispose() {
    unawaited(_changes.close());
  }
}

class _RecordingOutbox implements Outbox {
  final List<OutboxItem> items = [];
  final _changes = StreamController<int>.broadcast();

  @override
  Stream<int> get pendingChanges => _changes.stream;

  @override
  Future<void> enqueue(OutboxItem item) async {
    items.add(item);
    if (!_changes.isClosed) {
      _changes.add(items.length);
    }
  }

  @override
  Future<void> flush() async {}

  @override
  Future<int> pendingCount() async => items.length;

  void dispose() {
    unawaited(_changes.close());
  }
}

/// Simulates dragging along a raw Make Me a Hanzi median on [gestureFinder].
Future<void> _drawMedianStroke(
  WidgetTester tester,
  Finder gestureFinder,
  List<Offset> rawMedian, {
  bool reverse = false,
}) async {
  final box = tester.renderObject<RenderBox>(gestureFinder);
  final topLeft = box.localToGlobal(Offset.zero);
  final screenPts = StrokeMatcher.medianToScreen(rawMedian);
  final pts = reverse ? screenPts.reversed.toList() : screenPts;

  Offset toGlobal(Offset normalized) =>
      topLeft +
      Offset(
        normalized.dx / kHanziDesignSize * box.size.width,
        normalized.dy / kHanziDesignSize * box.size.height,
      );

  final gesture = await tester.startGesture(toGlobal(pts.first));
  for (var i = 1; i < pts.length; i++) {
    final start = pts[i - 1];
    final end = pts[i];
    const steps = 4;
    for (var s = 1; s <= steps; s++) {
      final pt = Offset.lerp(start, end, s / steps)!;
      await gesture.moveTo(toGlobal(pt));
    }
  }
  await gesture.up();
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SVG path parser and Make Me a Hanzi coordinate transform', () {
    test('transforms Offset(x, 900 - y) and scales to target canvas size', () {
      expect(
        hanziToScreenOffset(const Offset(230, 640)),
        const Offset(230, 260),
      );
      expect(
        hanziToScreenOffset(
          const Offset(230, 640),
          targetSize: const Size(512, 512),
        ),
        const Offset(115, 130),
      );
    });

    test('parses M, L, Q, C, Z SVG commands into bounded Path', () {
      final path = parseHanziSvgPath(
        'M 200 700 L 400 700 Q 500 600 400 500 C 350 450 250 450 200 500 Z',
        targetSize: const Size(512, 512),
      );
      final bounds = path.getBounds();
      expect(bounds.isEmpty, isFalse);
      expect(bounds.left, closeTo(100, 1));
      expect(bounds.top, closeTo(100, 1));
      expect(bounds.right, greaterThan(200));
      expect(bounds.bottom, greaterThan(180));
    });
  });

  group('AssetHanziRepository', () {
    test('loads bundled hanzi_strokes.json with Arphic license metadata', () async {
      final repo = AssetHanziRepository();
      final available = await repo.available();
      expect(available.length, greaterThanOrEqualTo(400));
      expect(available, containsAll(['你', '好', '口', '大']));

      expect(await repo.license, 'Arphic Public License');
      expect(await repo.attribution, contains('Make Me a Hanzi'));

      final hao = await repo.strokes('好');
      expect(hao, isNotNull);
      expect(hao!.hanzi, '好');
      expect(hao.strokes, isNotEmpty);
      expect(hao.medians.length, hao.strokes.length);

      for (final svg in hao.strokes) {
        final path = parseHanziSvgPath(svg, targetSize: const Size(300, 300));
        expect(path.getBounds().isEmpty, isFalse);
      }

      expect(await repo.strokes('Z'), isNull);
    });

    test('hanziRepositoryProvider returns AssetHanziRepository when !fakeData', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final repo = container.read(hanziRepositoryProvider);
      if (!AppConfig.fakeData) {
        expect(repo, isA<AssetHanziRepository>());
        expect(repo, isNot(isA<FakeImplementation>()));
      }
    });
  });

  group('WritingScreen widget tests', () {
    late _RecordingTtsService tts;
    late _StubPinyinService pinyin;
    late _RecordingProgressService progress;
    late _RecordingOutbox outbox;

    setUp(() {
      tts = _RecordingTtsService();
      pinyin = _StubPinyinService({
        '一': 'yī',
        '二': 'èr',
        '三': 'sān',
        '口': 'kǒu',
        '好': 'hǎo',
      });
      progress = _RecordingProgressService();
      outbox = _RecordingOutbox();
    });

    tearDown(() {
      progress.dispose();
      outbox.dispose();
    });

    Widget buildTestApp({
      String? initialHanzi,
      HanziRepository? hanziRepo,
      DatabaseHelper? databaseHelper,
      ThemeData? theme,
    }) {
      return ProviderScope(
        overrides: [
          hanziRepositoryProvider.overrideWithValue(
            hanziRepo ?? FakeHanziRepository(),
          ),
          ttsServiceProvider.overrideWithValue(tts),
          pinyinServiceProvider.overrideWithValue(pinyin),
          progressServiceProvider.overrideWithValue(progress),
          outboxProvider.overrideWithValue(outbox),
          if (databaseHelper != null)
            databaseProvider.overrideWithValue(databaseHelper),
        ],
        child: MaterialApp(
          theme: theme ?? AppTheme.lightTheme,
          home: WritingScreen(initialHanzi: initialHanzi),
        ),
      );
    }

    testWidgets('renders initial character, pinyin, TTS button, and grid toggle', (
      tester,
    ) async {
      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      expect(find.text('Luyện Viết Hán Tự'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('writing-current-hanzi'))).data,
        '一',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('writing-pinyin'))).data,
        'yī',
      );

      // TTS audio button triggers TtsService.speak
      await tester.tap(find.byKey(const Key('writing-tts')));
      await tester.pump();
      expect(tts.spoken, ['一']);

      // Grid toggles between 米 and 田
      expect(find.text('米'), findsOneWidget);
      await tester.tap(find.byKey(const Key('writing-grid-toggle')));
      await tester.pumpAndSettle();
      expect(find.text('田'), findsOneWidget);
      final gridPaint = tester.widget<CustomPaint>(
        find.byKey(const Key('writing-grid-paint')),
      );
      expect(
        (gridPaint.painter! as CalligraphyGridPainter).style,
        CalligraphyGridStyle.tian,
      );
    });

    testWidgets('supports initialHanzi and character selector from available()', (
      tester,
    ) async {
      await tester.pumpWidget(buildTestApp(initialHanzi: '口'));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('writing-current-hanzi'))).data,
        '口',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('writing-pinyin'))).data,
        'kǒu',
      );
      expect(find.textContaining('3 nét'), findsWidgets);

      // Select '三' from the character strip
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('writing-char-strip')),
          matching: find.text('三'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('writing-current-hanzi'))).data,
        '三',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('writing-pinyin'))).data,
        'sān',
      );
    });

    testWidgets('supports Watch, Trace (draw/undo/clear/hint), and Free modes', (
      tester,
    ) async {
      final fakeRepo = FakeHanziRepository();
      final kou = (await fakeRepo.strokes('口'))!;

      await tester.pumpWidget(
        buildTestApp(initialHanzi: '口', hanziRepo: fakeRepo),
      );
      await tester.pumpAndSettle();

      // Mode 1 (Xem): replay & start-trace controls are visible
      expect(find.byKey(const Key('writing-replay')), findsOneWidget);
      expect(find.byKey(const Key('writing-start-trace')), findsOneWidget);

      // Switch to Mode 2 (Tô)
      await tester.tap(find.byKey(const Key('writing-mode-trace')));
      await tester.pumpAndSettle();
      expect(find.text('0 / 3 nét'), findsOneWidget);

      // Draw stroke 0 and stroke 1 accurately on canvas
      final gestureFinder = find.byKey(const Key('writing-canvas-gesture'));
      expect(gestureFinder, findsOneWidget);
      await _drawMedianStroke(tester, gestureFinder, kou.medians[0]);
      await tester.pumpAndSettle();
      expect(find.text('1 / 3 nét'), findsOneWidget);

      await _drawMedianStroke(tester, gestureFinder, kou.medians[1]);
      await tester.pumpAndSettle();
      expect(find.text('2 / 3 nét'), findsOneWidget);

      // Trigger Next-stroke hint
      await tester.tap(find.byKey(const Key('writing-hint')));
      await tester.pump(const Duration(milliseconds: 200));
      final strokePaint = tester.widget<CustomPaint>(
        find.byKey(const Key('writing-strokes-paint')),
      );
      final painter = strokePaint.painter! as HanziStrokesPainter;
      expect(painter.hintStrokeIndex, 2);
      expect(painter.userStrokes.length, 2);
      await tester.pumpAndSettle();

      // Undo last stroke
      await tester.tap(find.byKey(const Key('writing-undo')));
      await tester.pumpAndSettle();
      expect(find.text('1 / 3 nét'), findsOneWidget);

      // Clear all strokes
      await tester.tap(find.byKey(const Key('writing-clear')));
      await tester.pumpAndSettle();
      expect(find.text('0 / 3 nét'), findsOneWidget);

      // Switch to Mode 3 (Viết tự do) and draw stroke 0 accurately
      await tester.tap(find.byKey(const Key('writing-mode-free')));
      await tester.pumpAndSettle();
      await _drawMedianStroke(tester, gestureFinder, kou.medians[0]);
      await tester.pumpAndSettle();
      expect(find.text('1 / 3 nét'), findsOneWidget);
    });

    testWidgets(
      'completes character on accurate strokes, shows score/actions, and records character_written + outbox + sqlite',
      (tester) async {
        sqfliteFfiInit();
        final dbHelper = DatabaseHelper(
          databaseOpener: () =>
              databaseFactoryFfi.openDatabase(inMemoryDatabasePath),
        );
        addTearDown(() async {
          await tester.runAsync(() => dbHelper.close());
        });

        final fakeRepo = FakeHanziRepository();
        final kou = (await fakeRepo.strokes('口'))!;

        await tester.pumpWidget(
          buildTestApp(
            initialHanzi: '口',
            hanziRepo: fakeRepo,
            databaseHelper: dbHelper,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('writing-mode-trace')));
        await tester.pumpAndSettle();

        final gestureFinder = find.byKey(const Key('writing-canvas-gesture'));
        for (final median in kou.medians) {
          await _drawMedianStroke(tester, gestureFinder, median);
          await tester.pumpAndSettle();
        }

        expect(find.text('3 / 3 nét'), findsOneWidget);
        expect(find.byKey(const Key('writing-completion-card')), findsOneWidget);
        expect(find.byKey(const Key('writing-score')), findsOneWidget);
        expect(find.text('100/100 điểm'), findsOneWidget);
        expect(find.byKey(const Key('writing-retry')), findsOneWidget);
        expect(find.byKey(const Key('writing-next-char')), findsOneWidget);

        // Wait for SQLite insert inside runAsync
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));

        // Verify LearningEventType.characterWritten recorded
        expect(progress.recorded, hasLength(1));
        final evt = progress.recorded.single;
        expect(evt.type, LearningEventType.characterWritten);
        expect(evt.refId, '口');
        expect(evt.xp, 2);
        expect(evt.score, 100);
        expect(evt.data, {
          'mode': 'trace',
          'wrong_strokes': 0,
          'hints': 0,
        });

        // Verify OutboxItem(kind: 'writing_attempt') enqueued
        expect(outbox.items, hasLength(1));
        final outboxItem = outbox.items.single;
        expect(outboxItem.kind, 'writing_attempt');
        expect(outboxItem.id, isNotEmpty);
        expect(outboxItem.payload['id'], outboxItem.id);
        expect(outboxItem.payload['hanzi'], '口');
        expect(outboxItem.payload['mode'], 'trace');
        expect(outboxItem.payload['wrong_strokes'], 0);
        expect(outboxItem.payload['hints_used'], 0);
        expect(outboxItem.payload['score'], 100);
        expect(outboxItem.payload['stroke_errors'], isEmpty);

        // Verify SQLite local_writing_attempts persisted
        final rows = await tester.runAsync(() async {
          final db = await dbHelper.database;
          return db.query('local_writing_attempts');
        });
        expect(rows, hasLength(1));
        expect(rows!.first['id'], outboxItem.id);
        expect(rows.first['hanzi'], '口');
        expect(rows.first['mode'], 'trace');
        expect(rows.first['wrong_strokes'], 0);
        expect(rows.first['hints_used'], 0);
        expect(rows.first['score'], 100.0);

        // Retry resets state cleanly
        await tester.tap(find.byKey(const Key('writing-retry')));
        await tester.pumpAndSettle();
        expect(find.text('0 / 3 nét'), findsOneWidget);
        expect(find.byKey(const Key('writing-completion-card')), findsNothing);
      },
    );

    testWidgets(
      'wrong direction and wrong order trigger feedback banner, activate hint animation, and deduct score',
      (tester) async {
        final fakeRepo = FakeHanziRepository();
        final kou = (await fakeRepo.strokes('口'))!;

        await tester.pumpWidget(
          buildTestApp(initialHanzi: '口', hanziRepo: fakeRepo),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('writing-mode-free')));
        await tester.pumpAndSettle();

        final gestureFinder = find.byKey(const Key('writing-canvas-gesture'));

        // 1. Draw stroke 0 in reverse -> wrongDirection
        await _drawMedianStroke(
          tester,
          gestureFinder,
          kou.medians[0],
          reverse: true,
        );
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('0 / 3 nét'), findsOneWidget);
        expect(find.byKey(const Key('writing-feedback')), findsOneWidget);
        expect(find.text('Sai hướng nét!'), findsOneWidget);

        var strokePaint = tester.widget<CustomPaint>(
          find.byKey(const Key('writing-strokes-paint')),
        );
        var painter = strokePaint.painter! as HanziStrokesPainter;
        expect(painter.hintStrokeIndex, 0);
        expect(painter.hintProgress, greaterThan(0));
        expect(painter.userStrokes, isEmpty);
        await tester.pumpAndSettle();

        // 2. Draw stroke 2 when stroke 0 is expected -> wrongOrder
        await _drawMedianStroke(tester, gestureFinder, kou.medians[2]);
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('0 / 3 nét'), findsOneWidget);
        expect(find.text('Sai thứ tự nét!'), findsOneWidget);
        strokePaint = tester.widget<CustomPaint>(
          find.byKey(const Key('writing-strokes-paint')),
        );
        painter = strokePaint.painter! as HanziStrokesPainter;
        expect(painter.hintStrokeIndex, 0);
        await tester.pumpAndSettle();

        // 3. Now complete all 3 strokes accurately
        for (final median in kou.medians) {
          await _drawMedianStroke(tester, gestureFinder, median);
          await tester.pumpAndSettle();
        }

        // Score = 100 - 2 * 20 = 60
        expect(find.text('60/100 điểm'), findsOneWidget);
        expect(progress.recorded, hasLength(1));
        expect(progress.recorded.single.score, 60);
        expect(progress.recorded.single.data, {
          'mode': 'free',
          'wrong_strokes': 2,
          'hints': 0,
        });

        expect(outbox.items, hasLength(1));
        final payload = outbox.items.single.payload;
        expect(payload['wrong_strokes'], 2);
        expect(payload['score'], 60);
        final errors = payload['stroke_errors'] as List<dynamic>;
        expect(errors, [
          {'stroke': 0, 'error': 'wrong_direction'},
          {'stroke': 0, 'error': 'wrong_order'},
        ]);
        expect(jsonEncode(errors), contains('wrong_direction'));
      },
    );

    testWidgets('next character button advances to the following Hanzi', (
      tester,
    ) async {
      final fakeRepo = FakeHanziRepository();
      final yi = (await fakeRepo.strokes('一'))!;

      await tester.pumpWidget(
        buildTestApp(initialHanzi: '一', hanziRepo: fakeRepo),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('writing-mode-trace')));
      await tester.pumpAndSettle();

      final gestureFinder = find.byKey(const Key('writing-canvas-gesture'));
      await _drawMedianStroke(tester, gestureFinder, yi.medians[0]);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('writing-next-char')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('writing-current-hanzi'))).data,
        '二',
      );
      expect(find.text('0 / 2 nét'), findsOneWidget);
    });

    testWidgets('works with AssetHanziRepository and dark theme', (tester) async {
      final assetRepo = AssetHanziRepository();
      await tester.runAsync(() => assetRepo.available());

      await tester.pumpWidget(
        buildTestApp(
          initialHanzi: '好',
          hanziRepo: assetRepo,
          theme: AppTheme.darkTheme,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('writing-current-hanzi'))).data,
        '好',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('writing-pinyin'))).data,
        'hǎo',
      );
      expect(find.textContaining('6 nét'), findsWidgets);
    });

    testWidgets('opens character picker sheet and filters characters', (
      tester,
    ) async {
      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('writing-picker-btn')));
      await tester.pumpAndSettle();

      expect(find.text('Chọn Chữ Hán (7)'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '大');
      await tester.pumpAndSettle();
      await tester.tap(find.text('大').last);
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('writing-current-hanzi'))).data,
        '大',
      );
    });

    testWidgets('appRouter navigates to /writing?hanzi=口', (tester) async {
      appRouter.go('/writing?hanzi=口');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            hanziRepositoryProvider.overrideWithValue(FakeHanziRepository()),
            ttsServiceProvider.overrideWithValue(tts),
            pinyinServiceProvider.overrideWithValue(pinyin),
          ],
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: appRouter,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Luyện Viết Hán Tự'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('writing-current-hanzi'))).data,
        '口',
      );
    });

    testWidgets('màn thấp: nét sổ dọc là nét viết, không phải cuộn trang', (tester) async {
      final repo = FakeHanziRepository();
      final kou = (await repo.strokes('口'))!;
      for (final size in const [Size(360, 480), Size(800, 380)]) {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(buildTestApp(initialHanzi: '口', hanziRepo: repo));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('writing-mode-trace')));
        await tester.pumpAndSettle();
        final canvas = find.byKey(const Key('writing-canvas-gesture'));
        await tester.ensureVisible(canvas);
        await tester.pumpAndSettle();
        await _drawMedianStroke(tester, canvas, kou.medians[0]);
        await tester.pumpAndSettle();
        expect(find.text('1 / 3 nét'), findsOneWidget, reason: '$size');
        expect(tester.takeException(), isNull, reason: '$size');
      }
    });
  });
}
