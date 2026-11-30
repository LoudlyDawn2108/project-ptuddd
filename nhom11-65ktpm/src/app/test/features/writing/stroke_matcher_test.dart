import 'package:chailish/core/contracts/hanzi_repository.dart';
import 'package:chailish/features/writing/domain/hanzi_svg_parser.dart';
import 'package:chailish/features/writing/domain/stroke_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeHanziRepository fakeRepo;
  const matcher = StrokeMatcher();

  setUp(() {
    fakeRepo = FakeHanziRepository();
  });

  group('StrokeMatcher geometry helpers', () {
    test('medianToScreen transforms Y-up Make Me a Hanzi coordinates via 900 - y', () {
      final screen = StrokeMatcher.medianToScreen(const [
        Offset(230, 640),
        Offset(260, 40),
      ]);
      expect(screen, [
        hanziToScreenOffset(const Offset(230, 640)),
        hanziToScreenOffset(const Offset(260, 40)),
      ]);
      expect(screen[0], const Offset(230, 260));
      expect(screen[1], const Offset(260, 860));
    });

    test('resample produces N = 32 equidistant points', () {
      final resampled = StrokeMatcher.resample(const [
        Offset(100, 500),
        Offset(720, 500),
      ]);
      expect(resampled, hasLength(StrokeMatcher.defaultSampleCount));
      expect(resampled.first, const Offset(100, 500));
      expect(resampled.last, const Offset(720, 500));

      final expectedStep = 620.0 / (StrokeMatcher.defaultSampleCount - 1);
      for (var i = 1; i < resampled.length; i++) {
        expect(
          (resampled[i] - resampled[i - 1]).distance,
          closeTo(expectedStep, 1e-6),
        );
      }
    });

    test('resample handles empty and single-point strokes safely', () {
      expect(StrokeMatcher.resample(const []), isEmpty);
      final single = StrokeMatcher.resample(const [Offset(300, 400)]);
      expect(single, hasLength(StrokeMatcher.defaultSampleCount));
      expect(single.every((p) => p == const Offset(300, 400)), isTrue);
    });
  });

  group('StrokeMatcher.matchStroke', () {
    test('matches accurate stroke and slightly jittered stroke', () async {
      final yi = (await fakeRepo.strokes('一'))!;
      final screenStroke = StrokeMatcher.medianToScreen(yi.medians[0]);

      final exact = matcher.matchStroke(
        userStroke: screenStroke,
        strokes: yi,
        expectedIndex: 0,
      );
      expect(exact.status, StrokeMatchStatus.matched);
      expect(exact.isMatch, isTrue);
      expect(exact.errorCode, isNull);
      expect(exact.directionCosine, closeTo(1.0, 1e-4));
      expect(exact.frechetDistance, closeTo(0.0, 1e-4));

      // Slightly shifted + shorter horizontal stroke within finger tolerance
      final noisy = matcher.matchStroke(
        userStroke: const [
          Offset(190, 535),
          Offset(520, 520),
          Offset(830, 530),
        ],
        strokes: yi,
        expectedIndex: 0,
      );
      expect(noisy.status, StrokeMatchStatus.matched);
      expect(noisy.isMatch, isTrue);
    });

    test('matches multi-segment corner stroke when drawn with corner', () async {
      final kou = (await fakeRepo.strokes('口'))!;
      final cornerMedian = StrokeMatcher.medianToScreen(kou.medians[1]);
      final slightlyRounded = [
        cornerMedian[0] + const Offset(15, 10),
        cornerMedian[1] + const Offset(-35, 25),
        cornerMedian[2] + const Offset(-10, -15),
      ];

      final res = matcher.matchStroke(
        userStroke: slightlyRounded,
        strokes: kou,
        expectedIndex: 1,
      );
      expect(res.status, StrokeMatchStatus.matched);
      expect(res.isMatch, isTrue);
    });

    test('detects wrongDirection when drawn in reverse', () async {
      final yi = (await fakeRepo.strokes('一'))!;
      final reversed = StrokeMatcher.medianToScreen(yi.medians[0]).reversed.toList();

      final res = matcher.matchStroke(
        userStroke: reversed,
        strokes: yi,
        expectedIndex: 0,
      );
      expect(res.status, StrokeMatchStatus.wrongDirection);
      expect(res.isMatch, isFalse);
      expect(res.errorCode, 'wrong_direction');
      expect(res.directionCosine, lessThan(-0.5));

      // Also verify reverse on vertical stroke of '十'
      final shi = (await fakeRepo.strokes('十'))!;
      final reversedVertical =
          StrokeMatcher.medianToScreen(shi.medians[1]).reversed.toList();
      final resVertical = matcher.matchStroke(
        userStroke: reversedVertical,
        strokes: shi,
        expectedIndex: 1,
      );
      expect(resVertical.status, StrokeMatchStatus.wrongDirection);
    });

    test('detects wrongOrder when user draws another stroke first', () async {
      final san = (await fakeRepo.strokes('三'))!;
      final bottomStroke = StrokeMatcher.medianToScreen(san.medians[2]);

      final res = matcher.matchStroke(
        userStroke: bottomStroke,
        strokes: san,
        expectedIndex: 0,
      );
      expect(res.status, StrokeMatchStatus.wrongOrder);
      expect(res.isMatch, isFalse);
      expect(res.errorCode, 'wrong_order');
      expect(res.matchedStrokeIndex, 2);

      // Drawing stroke 2 (bottom horizontal) when stroke 0 (left vertical) is expected on '口'
      final kou = (await fakeRepo.strokes('口'))!;
      final kouBottom = StrokeMatcher.medianToScreen(kou.medians[2]);
      final kouRes = matcher.matchStroke(
        userStroke: kouBottom,
        strokes: kou,
        expectedIndex: 0,
      );
      expect(kouRes.status, StrokeMatchStatus.wrongOrder);
      expect(kouRes.matchedStrokeIndex, 2);
    });

    test('detects offPath for far, wrong-shape, shortcutted corner, or tap', () async {
      final kou = (await fakeRepo.strokes('口'))!;

      // Diagonal shortcut skipping the top-right corner of stroke 1
      final cornerMedian = StrokeMatcher.medianToScreen(kou.medians[1]);
      final shortcut = matcher.matchStroke(
        userStroke: [cornerMedian.first, cornerMedian.last],
        strokes: kou,
        expectedIndex: 1,
      );
      expect(shortcut.status, StrokeMatchStatus.offPath);
      expect(shortcut.errorCode, 'off_path');

      // Completely unrelated stroke far from expected stroke 0
      final farAway = matcher.matchStroke(
        userStroke: const [Offset(880, 120), Offset(920, 420)],
        strokes: kou,
        expectedIndex: 0,
      );
      expect(farAway.status, StrokeMatchStatus.offPath);

      // Single-point tap on a long stroke
      final tap = matcher.matchStroke(
        userStroke: [StrokeMatcher.medianToScreen(kou.medians[0]).first],
        strokes: kou,
        expectedIndex: 0,
      );
      expect(tap.status, StrokeMatchStatus.offPath);
    });
  });

  group('StrokeMatcher.scoreCharacter', () {
    test('returns 100 for perfect character and deducts for wrong strokes & hints', () {
      expect(StrokeMatcher.scoreCharacter(3, 0, 0), 100);
      expect(StrokeMatcher.scoreCharacter(3, 1, 0), 80);
      expect(StrokeMatcher.scoreCharacter(3, 1, 1), 75);
      expect(StrokeMatcher.scoreCharacter(10, 1, 0), 90);
      expect(StrokeMatcher.scoreCharacter(10, 2, 2), 70);
    });

    test('clamps score to 0..100 and handles zero strokeCount', () {
      expect(StrokeMatcher.scoreCharacter(3, 20, 10), 0);
      expect(StrokeMatcher.scoreCharacter(1, -2, -1), 100);
      expect(StrokeMatcher.scoreCharacter(0, 0, 0), 0);
    });
  });
}
