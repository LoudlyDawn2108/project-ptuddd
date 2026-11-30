import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/contracts/models/hanzi.dart';
import '../../domain/hanzi_svg_parser.dart';

/// Calligraphy grid style for the writing canvas.
enum CalligraphyGridStyle {
  /// 米字格 (cross + diagonals).
  mi,

  /// 田字格 (cross only).
  tian,
}

/// Practice mode on the Hanzi writing canvas.
enum WritingMode {
  /// Mode 1 (Xem): animated stroke-by-stroke playback.
  watch,

  /// Mode 2 (Tô): faint reference strokes + interactive finger drawing.
  trace,

  /// Mode 3 (Viết tự do): blank grid + freehand drawing.
  free,
}

/// Paints a classic 米 (mi) or 田 (tian) calligraphy grid.
class CalligraphyGridPainter extends CustomPainter {
  final CalligraphyGridStyle style;
  final Color borderColor;
  final Color guideColor;

  const CalligraphyGridPainter({
    required this.style,
    required this.borderColor,
    required this.guideColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawRect(rect.deflate(0.8), borderPaint);

    final guidePaint = Paint()
      ..color = guideColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    final cx = size.width / 2;
    final cy = size.height / 2;

    _drawDashedLine(canvas, Offset(cx, 0), Offset(cx, size.height), guidePaint);
    _drawDashedLine(canvas, Offset(0, cy), Offset(size.width, cy), guidePaint);

    if (style == CalligraphyGridStyle.mi) {
      _drawDashedLine(canvas, Offset.zero, Offset(size.width, size.height), guidePaint);
      _drawDashedLine(canvas, Offset(size.width, 0), Offset(0, size.height), guidePaint);
    }
  }

  void _drawDashedLine(Canvas canvas, Offset start, Offset end, Paint paint) {
    const dashLength = 6.0;
    const gapLength = 5.0;
    final delta = end - start;
    final totalLength = delta.distance;
    if (totalLength <= 0) return;

    final dir = delta / totalLength;
    var distance = 0.0;
    while (distance < totalLength) {
      final segEnd = math.min(distance + dashLength, totalLength);
      canvas.drawLine(
        start + dir * distance,
        start + dir * segEnd,
        paint,
      );
      distance += dashLength + gapLength;
    }
  }

  @override
  bool shouldRepaint(CalligraphyGridPainter oldDelegate) =>
      oldDelegate.style != style ||
      oldDelegate.borderColor != borderColor ||
      oldDelegate.guideColor != guideColor;
}

/// Paints reference Hanzi strokes, animated playback/hints, and user ink strokes.
class HanziStrokesPainter extends CustomPainter {
  final HanziStrokes? hanziStrokes;
  final WritingMode mode;

  /// Continuous stroke progress in `0 .. strokeCount` for [WritingMode.watch].
  final double playbackProgress;

  /// Completed user strokes in normalized 1024x1024 screen coordinates.
  final List<List<Offset>> userStrokes;

  /// In-progress user stroke in normalized 1024x1024 screen coordinates.
  final List<Offset> activeStroke;

  /// Index of the stroke being hinted in [WritingMode.trace] or [WritingMode.free].
  final int? hintStrokeIndex;

  /// Animation progress `0.0 .. 1.0` for [hintStrokeIndex].
  final double hintProgress;

  final Color referenceColor;
  final Color animatedStrokeColor;
  final Color userInkColor;
  final Color hintColor;

  const HanziStrokesPainter({
    required this.hanziStrokes,
    required this.mode,
    required this.playbackProgress,
    required this.userStrokes,
    required this.activeStroke,
    required this.hintStrokeIndex,
    required this.hintProgress,
    required this.referenceColor,
    required this.animatedStrokeColor,
    required this.userInkColor,
    required this.hintColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final data = hanziStrokes;
    if (data != null) {
      switch (mode) {
        case WritingMode.watch:
          _paintReferenceOutlines(canvas, size, data, referenceColor);
          _paintAnimatedPlayback(canvas, size, data);
        case WritingMode.trace:
          _paintReferenceOutlines(canvas, size, data, referenceColor);
          _paintHint(canvas, size, data);
        case WritingMode.free:
          _paintHint(canvas, size, data);
      }
    }

    if (mode != WritingMode.watch) {
      _paintUserStrokes(canvas, size);
    }
  }

  void _paintReferenceOutlines(
    Canvas canvas,
    Size size,
    HanziStrokes data,
    Color color,
  ) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    for (final svg in data.strokes) {
      final path = parseHanziSvgPath(svg, targetSize: size);
      canvas.drawPath(path, paint);
    }
  }

  void _paintAnimatedPlayback(Canvas canvas, Size size, HanziStrokes data) {
    for (var i = 0; i < data.strokes.length; i++) {
      final t = (playbackProgress - i).clamp(0.0, 1.0);
      if (t <= 0) continue;
      final median = i < data.medians.length ? data.medians[i] : const <Offset>[];
      _paintRevealedStroke(
        canvas,
        size,
        svg: data.strokes[i],
        median: median,
        t: t,
        color: animatedStrokeColor,
        showStartDot: t < 1.0,
      );
    }
  }

  void _paintHint(Canvas canvas, Size size, HanziStrokes data) {
    final idx = hintStrokeIndex;
    if (idx == null || idx < 0 || idx >= data.strokes.length) return;
    final median = idx < data.medians.length ? data.medians[idx] : const <Offset>[];
    _paintRevealedStroke(
      canvas,
      size,
      svg: data.strokes[idx],
      median: median,
      t: hintProgress.clamp(0.05, 1.0),
      color: hintColor.withValues(alpha: 0.78),
      showStartDot: true,
    );
  }

  void _paintRevealedStroke(
    Canvas canvas,
    Size size, {
    required String svg,
    required List<Offset> median,
    required double t,
    required Color color,
    required bool showStartDot,
  }) {
    final outline = parseHanziSvgPath(svg, targetSize: size);
    if (t >= 1.0) {
      canvas.drawPath(
        outline,
        Paint()
          ..color = color
          ..style = PaintingStyle.fill,
      );
      return;
    }

    if (median.length >= 2) {
      final medianPath = Path();
      final first = hanziToScreenOffset(median.first, targetSize: size);
      medianPath.moveTo(first.dx, first.dy);
      for (final rawPt in median.skip(1)) {
        final pt = hanziToScreenOffset(rawPt, targetSize: size);
        medianPath.lineTo(pt.dx, pt.dy);
      }

      final metrics = medianPath.computeMetrics().toList();
      final totalLen = metrics.fold<double>(0, (sum, m) => sum + m.length);
      if (totalLen > 0) {
        final targetLen = totalLen * t;
        final partial = Path();
        var remaining = targetLen;
        for (final m in metrics) {
          if (remaining <= 0) break;
          final take = math.min(remaining, m.length);
          partial.addPath(m.extractPath(0, take), Offset.zero);
          remaining -= take;
        }

        final scale = size.width / kHanziDesignSize;
        canvas.save();
        canvas.clipPath(outline);
        canvas.drawPath(
          partial,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 220.0 * scale
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
        canvas.restore();

        if (showStartDot) {
          canvas.drawCircle(
            first,
            math.max(4.5, 18.0 * scale),
            Paint()..color = hintColor,
          );
        }
        return;
      }
    }

    canvas.drawPath(
      outline,
      Paint()
        ..color = color.withValues(alpha: color.a * t)
        ..style = PaintingStyle.fill,
    );
  }

  void _paintUserStrokes(Canvas canvas, Size size) {
    final strokeWidth = (size.width * 0.052).clamp(8.0, 22.0);
    final strokePaint = Paint()
      ..color = userInkColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final dotPaint = Paint()
      ..color = userInkColor
      ..style = PaintingStyle.fill;

    void drawOne(List<Offset> normalizedPts) {
      if (normalizedPts.isEmpty) return;
      final pts = [
        for (final p in normalizedPts) scaleHanziScreenOffset(p, size),
      ];
      if (pts.length == 1) {
        canvas.drawCircle(pts.first, strokeWidth / 2, dotPaint);
        return;
      }
      if (pts.length == 2) {
        canvas.drawLine(pts[0], pts[1], strokePaint);
        return;
      }
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length - 1; i++) {
        final mid = Offset(
          (pts[i].dx + pts[i + 1].dx) / 2,
          (pts[i].dy + pts[i + 1].dy) / 2,
        );
        path.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
      }
      path.lineTo(pts.last.dx, pts.last.dy);
      canvas.drawPath(path, strokePaint);
    }

    for (final stroke in userStrokes) {
      drawOne(stroke);
    }
    if (activeStroke.isNotEmpty) {
      drawOne(activeStroke);
    }
  }

  @override
  bool shouldRepaint(HanziStrokesPainter oldDelegate) =>
      oldDelegate.hanziStrokes != hanziStrokes ||
      oldDelegate.mode != mode ||
      oldDelegate.playbackProgress != playbackProgress ||
      oldDelegate.userStrokes != userStrokes ||
      oldDelegate.activeStroke != activeStroke ||
      oldDelegate.hintStrokeIndex != hintStrokeIndex ||
      oldDelegate.hintProgress != hintProgress ||
      oldDelegate.referenceColor != referenceColor ||
      oldDelegate.animatedStrokeColor != animatedStrokeColor ||
      oldDelegate.userInkColor != userInkColor ||
      oldDelegate.hintColor != hintColor;
}
