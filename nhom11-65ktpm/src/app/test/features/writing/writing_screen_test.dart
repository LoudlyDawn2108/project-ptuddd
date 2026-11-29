import 'package:chailish/core/contracts/contracts.dart';
import 'package:chailish/core/routing/app_router.dart';
import 'package:chailish/core/theme/app_theme.dart';
import 'package:chailish/features/writing/data/asset_hanzi_repository.dart';
import 'package:chailish/features/writing/domain/hanzi_svg_parser.dart';
import 'package:chailish/features/writing/presentation/painters/hanzi_canvas_painter.dart';
import 'package:chailish/features/writing/presentation/screens/writing_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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

    setUp(() {
      tts = _RecordingTtsService();
      pinyin = _StubPinyinService({
        '一': 'yī',
        '二': 'èr',
        '三': 'sān',
        '口': 'kǒu',
        '好': 'hǎo',
      });
    });

    Widget buildTestApp({
      String? initialHanzi,
      HanziRepository? hanziRepo,
      ThemeData? theme,
    }) {
      return ProviderScope(
        overrides: [
          hanziRepositoryProvider.overrideWithValue(
            hanziRepo ?? FakeHanziRepository(),
          ),
          ttsServiceProvider.overrideWithValue(tts),
          pinyinServiceProvider.overrideWithValue(pinyin),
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
      await tester.pumpWidget(buildTestApp(initialHanzi: '口'));
      await tester.pumpAndSettle();

      // Mode 1 (Xem): replay & start-trace controls are visible
      expect(find.byKey(const Key('writing-replay')), findsOneWidget);
      expect(find.byKey(const Key('writing-start-trace')), findsOneWidget);

      // Switch to Mode 2 (Tô)
      await tester.tap(find.byKey(const Key('writing-mode-trace')));
      await tester.pumpAndSettle();
      expect(find.text('0 / 3 nét'), findsOneWidget);

      // Draw a vertical stroke and a horizontal stroke on canvas
      final gestureFinder = find.byKey(const Key('writing-canvas-gesture'));
      expect(gestureFinder, findsOneWidget);
      await tester.drag(gestureFinder, const Offset(0, 80));
      await tester.pumpAndSettle();
      expect(find.text('1 / 3 nét'), findsOneWidget);

      await tester.drag(gestureFinder, const Offset(80, 0));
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

      // Switch to Mode 3 (Viết tự do)
      await tester.tap(find.byKey(const Key('writing-mode-free')));
      await tester.pumpAndSettle();
      await tester.drag(gestureFinder, const Offset(60, 60));
      await tester.pumpAndSettle();
      expect(find.text('1 / 3 nét'), findsOneWidget);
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
  });
}
