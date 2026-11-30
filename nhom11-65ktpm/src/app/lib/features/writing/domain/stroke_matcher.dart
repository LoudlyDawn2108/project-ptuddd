import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import '../../../core/contracts/models/hanzi.dart';
import 'hanzi_svg_parser.dart';

/// Verification outcome for a single drawn stroke against [HanziStrokes.medians].
enum StrokeMatchStatus {
  /// Stroke matches the expected median within tolerance.
  matched,

  /// Stroke lies along the expected path, but was drawn in the opposite direction.
  wrongDirection,

  /// Stroke matches a different stroke in the character rather than the expected one.
  wrongOrder,

  /// Stroke deviates too far from the expected path (and does not match another stroke).
  offPath,
}

/// Detailed result returned by [StrokeMatcher.matchStroke].
class StrokeMatchResult {
  final StrokeMatchStatus status;
  final int expectedStrokeIndex;
  final int? matchedStrokeIndex;
  final double startDistance;
  final double endDistance;
  final double meanDistance;
  final double frechetDistance;
  final double directionCosine;

  const StrokeMatchResult({
    required this.status,
    required this.expectedStrokeIndex,
    this.matchedStrokeIndex,
    required this.startDistance,
    required this.endDistance,
    required this.meanDistance,
    required this.frechetDistance,
    required this.directionCosine,
  });

  bool get isMatch => status == StrokeMatchStatus.matched;

  /// Wire error code compatible with `WritingAttempt.stroke_errors`.
  String? get errorCode => switch (status) {
    StrokeMatchStatus.matched => null,
    StrokeMatchStatus.wrongDirection => 'wrong_direction',
    StrokeMatchStatus.wrongOrder => 'wrong_order',
    StrokeMatchStatus.offPath => 'off_path',
  };
}

/// Pure-Dart Hanzi stroke verification algorithm operating in Make Me a Hanzi's
/// normalized `1024 x 1024` screen coordinate system (`Offset(x, 900 - y)`).
class StrokeMatcher {
  static const int defaultSampleCount = 32;

  final int sampleCount;
  final double maxEndpointDistance;
  final double maxMeanDistance;
  final double maxFrechetDistance;
  final double minDirectionCosine;
  final double minStrokeLength;

  const StrokeMatcher({
    this.sampleCount = defaultSampleCount,
    this.maxEndpointDistance = 240.0,
    this.maxMeanDistance = 190.0,
    this.maxFrechetDistance = 270.0,
    this.minDirectionCosine = 0.25,
    this.minStrokeLength = 20.0,
  });

  /// Converts a raw Make Me a Hanzi median (`1024 x 1024`, Y-up, baseline 900)
  /// to normalized `1024 x 1024` screen coordinates (Y-down), matching
  /// [hanziToScreenOffset] and `_userStrokes` in `WritingScreen`.
  static List<Offset> medianToScreen(List<Offset> rawMedian) => [
    for (final pt in rawMedian) hanziToScreenOffset(pt),
  ];

  /// Total Euclidean length of polyline [points].
  static double pathLength(List<Offset> points) {
    if (points.length < 2) return 0.0;
    var total = 0.0;
    for (var i = 1; i < points.length; i++) {
      total += (points[i] - points[i - 1]).distance;
    }
    return total;
  }

  /// Resamples [points] into [count] equidistant points along the polyline.
  static List<Offset> resample(
    List<Offset> points, {
    int count = defaultSampleCount,
  }) {
    if (points.isEmpty || count <= 0) return const [];
    if (count == 1) return [points.first];
    if (points.length == 1) return List<Offset>.filled(count, points.first);

    final cumDist = Float64List(points.length);
    for (var i = 1; i < points.length; i++) {
      cumDist[i] = cumDist[i - 1] + (points[i] - points[i - 1]).distance;
    }

    final totalLength = cumDist.last;
    if (totalLength <= 1e-6) {
      return List<Offset>.filled(count, points.first);
    }

    final result = <Offset>[points.first];
    final step = totalLength / (count - 1);
    var segIndex = 0;

    for (var k = 1; k < count - 1; k++) {
      final target = k * step;
      while (segIndex < points.length - 2 && cumDist[segIndex + 1] < target) {
        segIndex++;
      }
      final segStart = cumDist[segIndex];
      final segLen = cumDist[segIndex + 1] - segStart;
      if (segLen <= 1e-9) {
        result.add(points[segIndex]);
      } else {
        final t = ((target - segStart) / segLen).clamp(0.0, 1.0);
        result.add(Offset.lerp(points[segIndex], points[segIndex + 1], t)!);
      }
    }

    result.add(points.last);
    return result;
  }

  /// Average pointwise Euclidean distance between equal-length curves [a] and [b].
  static double meanPointDistance(List<Offset> a, List<Offset> b) {
    final len = math.min(a.length, b.length);
    if (len == 0) return double.infinity;
    var sum = 0.0;
    for (var i = 0; i < len; i++) {
      sum += (a[i] - b[i]).distance;
    }
    return sum / len;
  }

  /// Discrete Fréchet distance between polylines [a] and [b].
  static double discreteFrechetDistance(List<Offset> a, List<Offset> b) {
    final n = a.length;
    final m = b.length;
    if (n == 0 || m == 0) return double.infinity;

    final ca = Float64List(n * m);
    ca[0] = (a[0] - b[0]).distance;
    for (var i = 1; i < n; i++) {
      ca[i * m] = math.max(ca[(i - 1) * m], (a[i] - b[0]).distance);
    }
    for (var j = 1; j < m; j++) {
      ca[j] = math.max(ca[j - 1], (a[0] - b[j]).distance);
    }
    for (var i = 1; i < n; i++) {
      for (var j = 1; j < m; j++) {
        final prevMin = math.min(
          ca[(i - 1) * m + j],
          math.min(ca[(i - 1) * m + j - 1], ca[i * m + j - 1]),
        );
        ca[i * m + j] = math.max(prevMin, (a[i] - b[j]).distance);
      }
    }
    return ca[n * m - 1];
  }

  /// Cosine similarity of stroke drawing direction in `[-1.0, 1.0]`.
  ///
  /// Combines average segment tangent alignment and overall start-to-end
  /// vector alignment so both straight strokes and multi-segment corners are
  /// evaluated reliably.
  static double directionCosine(List<Offset> a, List<Offset> b) {
    final count = math.min(a.length, b.length);
    if (count < 2) return 0.0;

    var tangentSum = 0.0;
    var weightSum = 0.0;
    for (var i = 0; i < count - 1; i++) {
      final da = a[i + 1] - a[i];
      final db = b[i + 1] - b[i];
      final la = da.distance;
      final lb = db.distance;
      if (la > 1e-6 && lb > 1e-6) {
        final cos = (da.dx * db.dx + da.dy * db.dy) / (la * lb);
        final w = math.min(la, lb);
        tangentSum += cos * w;
        weightSum += w;
      }
    }
    final tangentCos = weightSum > 0
        ? (tangentSum / weightSum).clamp(-1.0, 1.0)
        : 0.0;

    final va = a.last - a.first;
    final vb = b.last - b.first;
    final la = va.distance;
    final lb = vb.distance;
    if (la >= 25.0 && lb >= 25.0) {
      final overallCos = ((va.dx * vb.dx + va.dy * vb.dy) / (la * lb)).clamp(
        -1.0,
        1.0,
      );
      return (0.5 * overallCos + 0.5 * tangentCos).clamp(-1.0, 1.0);
    }
    return tangentCos;
  }

  /// Evaluates [userStroke] (normalized `1024 x 1024` screen space) against
  /// `strokes.medians[expectedIndex]` (raw Make Me a Hanzi Y-up space).
  StrokeMatchResult matchStroke({
    required List<Offset> userStroke,
    required HanziStrokes strokes,
    required int expectedIndex,
  }) {
    if (expectedIndex < 0 ||
        expectedIndex >= strokes.medians.length ||
        userStroke.isEmpty) {
      return StrokeMatchResult(
        status: StrokeMatchStatus.offPath,
        expectedStrokeIndex: expectedIndex,
        startDistance: double.infinity,
        endDistance: double.infinity,
        meanDistance: double.infinity,
        frechetDistance: double.infinity,
        directionCosine: 0.0,
      );
    }

    final userResampled = resample(userStroke, count: sampleCount);
    final userLen = pathLength(userStroke);

    final expectedScreen = medianToScreen(strokes.medians[expectedIndex]);
    final expectedResampled = resample(expectedScreen, count: sampleCount);
    final expectedLen = pathLength(expectedScreen);

    final forward = _evaluate(
      userResampled,
      userLen,
      expectedResampled,
      expectedLen,
    );
    if (forward.passes) {
      return StrokeMatchResult(
        status: StrokeMatchStatus.matched,
        expectedStrokeIndex: expectedIndex,
        matchedStrokeIndex: expectedIndex,
        startDistance: forward.startDist,
        endDistance: forward.endDist,
        meanDistance: forward.meanDist,
        frechetDistance: forward.frechetDist,
        directionCosine: forward.dirCos,
      );
    }

    // Check whether the user traced the expected stroke in the reverse direction.
    final reversedUser = userResampled.reversed.toList(growable: false);
    final reversed = _evaluate(
      reversedUser,
      userLen,
      expectedResampled,
      expectedLen,
    );
    final clearlyReversed =
        reversed.passes ||
        (forward.dirCos < -0.25 &&
            (expectedLen < 60.0 || userLen >= minStrokeLength) &&
            reversed.meanDist <= maxMeanDistance &&
            reversed.frechetDist <= maxFrechetDistance * 1.2);
    if (clearlyReversed) {
      return StrokeMatchResult(
        status: StrokeMatchStatus.wrongDirection,
        expectedStrokeIndex: expectedIndex,
        startDistance: forward.startDist,
        endDistance: forward.endDist,
        meanDistance: forward.meanDist,
        frechetDistance: forward.frechetDist,
        directionCosine: forward.dirCos,
      );
    }

    // Check whether the drawn stroke matches a different stroke of this character.
    int? bestOtherIndex;
    double bestOtherScore = double.infinity;
    for (var j = 0; j < strokes.medians.length; j++) {
      if (j == expectedIndex) continue;
      final otherScreen = medianToScreen(strokes.medians[j]);
      final otherResampled = resample(otherScreen, count: sampleCount);
      final otherLen = pathLength(otherScreen);
      final candidate = _evaluate(
        userResampled,
        userLen,
        otherResampled,
        otherLen,
      );
      if (candidate.passes) {
        final combinedDist = candidate.meanDist + candidate.frechetDist;
        final preferRemaining =
            j > expectedIndex &&
            bestOtherIndex != null &&
            bestOtherIndex < expectedIndex;
        if (bestOtherIndex == null ||
            preferRemaining ||
            combinedDist < bestOtherScore) {
          bestOtherIndex = j;
          bestOtherScore = combinedDist;
        }
      }
    }

    if (bestOtherIndex != null) {
      return StrokeMatchResult(
        status: StrokeMatchStatus.wrongOrder,
        expectedStrokeIndex: expectedIndex,
        matchedStrokeIndex: bestOtherIndex,
        startDistance: forward.startDist,
        endDistance: forward.endDist,
        meanDistance: forward.meanDist,
        frechetDistance: forward.frechetDist,
        directionCosine: forward.dirCos,
      );
    }

    return StrokeMatchResult(
      status: StrokeMatchStatus.offPath,
      expectedStrokeIndex: expectedIndex,
      startDistance: forward.startDist,
      endDistance: forward.endDist,
      meanDistance: forward.meanDist,
      frechetDistance: forward.frechetDist,
      directionCosine: forward.dirCos,
    );
  }

  /// Computes a `0 .. 100` character score starting at 100 and deducting
  /// penalties for [wrongStrokes] and [hintsUsed].
  static double scoreCharacter(
    int strokeCount,
    int wrongStrokes,
    int hintsUsed,
  ) {
    if (strokeCount <= 0) return 0.0;
    final strokePenalty = (100.0 / math.max(strokeCount, 4)).clamp(8.0, 20.0);
    const hintPenalty = 5.0;
    final raw =
        100.0 -
        (math.max(0, wrongStrokes) * strokePenalty) -
        (math.max(0, hintsUsed) * hintPenalty);
    return raw.clamp(0.0, 100.0).roundToDouble();
  }

  _CandidateMetrics _evaluate(
    List<Offset> userResampled,
    double userLen,
    List<Offset> refResampled,
    double refLen,
  ) {
    final startDist = (userResampled.first - refResampled.first).distance;
    final endDist = (userResampled.last - refResampled.last).distance;
    final meanDist = meanPointDistance(userResampled, refResampled);
    final frechetDist = discreteFrechetDistance(userResampled, refResampled);
    final dirCos = directionCosine(userResampled, refResampled);

    final lengthEnough = refLen < 60.0 || userLen >= minStrokeLength;
    final directionOk =
        (refLen < 40.0 && userLen < 40.0) || dirCos >= minDirectionCosine;
    final passes =
        lengthEnough &&
        directionOk &&
        startDist <= maxEndpointDistance &&
        endDist <= maxEndpointDistance &&
        meanDist <= maxMeanDistance &&
        frechetDist <= maxFrechetDistance;

    return _CandidateMetrics(
      startDist: startDist,
      endDist: endDist,
      meanDist: meanDist,
      frechetDist: frechetDist,
      dirCos: dirCos,
      passes: passes,
    );
  }
}

class _CandidateMetrics {
  final double startDist;
  final double endDist;
  final double meanDist;
  final double frechetDist;
  final double dirCos;
  final bool passes;

  const _CandidateMetrics({
    required this.startDist,
    required this.endDist,
    required this.meanDist,
    required this.frechetDist,
    required this.dirCos,
    required this.passes,
  });
}
