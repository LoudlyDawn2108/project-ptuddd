import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../../core/contracts/models/hanzi.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/glass.dart';
import '../../domain/hanzi_svg_parser.dart';
import '../painters/hanzi_canvas_painter.dart';

/// Square Liquid Glass calligraphy canvas supporting animated playback,
/// trace guides, freehand drawing, and 米/田 grids.
class HanziWritingCanvas extends StatelessWidget {
  final HanziStrokes? hanziStrokes;
  final WritingMode mode;
  final CalligraphyGridStyle gridStyle;
  final double playbackProgress;
  final List<List<Offset>> userStrokes;
  final List<Offset> activeStroke;
  final int? hintStrokeIndex;
  final double hintProgress;
  final ValueChanged<Offset>? onStrokeStart;
  final ValueChanged<Offset>? onStrokeUpdate;
  final VoidCallback? onStrokeEnd;

  const HanziWritingCanvas({
    super.key,
    required this.hanziStrokes,
    required this.mode,
    required this.gridStyle,
    required this.playbackProgress,
    required this.userStrokes,
    required this.activeStroke,
    this.hintStrokeIndex,
    this.hintProgress = 1.0,
    this.onStrokeStart,
    this.onStrokeUpdate,
    this.onStrokeEnd,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final radius = BorderRadius.circular(AppTheme.radiusLarge);
    final interactive = mode != WritingMode.watch;

    return GlassCard(
      padding: EdgeInsets.zero,
      thick: true,
      borderRadius: radius,
      child: ClipRSuperellipse(
        borderRadius: radius,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final side = constraints.biggest.shortestSide;
            final canvasSize = Size.square(side);

            Widget content = SizedBox.square(
              dimension: side,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    key: const Key('writing-grid-paint'),
                    painter: CalligraphyGridPainter(
                      style: gridStyle,
                      borderColor: scheme.outlineVariant,
                      guideColor: scheme.outlineVariant.withValues(alpha: 0.7),
                    ),
                  ),
                  CustomPaint(
                    key: const Key('writing-strokes-paint'),
                    painter: HanziStrokesPainter(
                      hanziStrokes: hanziStrokes,
                      mode: mode,
                      playbackProgress: playbackProgress,
                      userStrokes: userStrokes,
                      activeStroke: activeStroke,
                      hintStrokeIndex: hintStrokeIndex,
                      hintProgress: hintProgress,
                      referenceColor: scheme.onSurface.withValues(alpha: 0.14),
                      animatedStrokeColor: scheme.onSurface,
                      userInkColor: scheme.onSurface,
                      hintColor: AppColors.heather,
                    ),
                  ),
                  if (hanziStrokes != null)
                    Positioned(
                      top: 12,
                      right: 12,
                      child: _StrokeCounterBadge(
                        mode: mode,
                        userStrokeCount: userStrokes.length,
                        playbackProgress: playbackProgress,
                        totalStrokes: hanziStrokes!.strokeCount,
                      ),
                    ),
                ],
              ),
            );

            if (interactive) {
              // Ngưỡng nhận nét nhỏ hơn ngưỡng cuộn: khi bảng viết nằm trong vùng cuộn
              // (màn thấp), nét sổ dọc không bị hiểu nhầm thành thao tác cuộn trang.
              final canvas = GestureDetector(
                key: const Key('writing-canvas-gesture'),
                behavior: HitTestBehavior.opaque,
                onPanStart: (details) => onStrokeStart?.call(
                  toNormalizedHanziOffset(details.localPosition, canvasSize),
                ),
                onPanUpdate: (details) => onStrokeUpdate?.call(
                  toNormalizedHanziOffset(details.localPosition, canvasSize),
                ),
                onPanEnd: (_) => onStrokeEnd?.call(),
                onPanCancel: () => onStrokeEnd?.call(),
                child: content,
              );
              content = MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  gestureSettings: const DeviceGestureSettings(touchSlop: 4),
                ),
                child: canvas,
              );
            }

            return content;
          },
        ),
      ),
    );
  }
}

class _StrokeCounterBadge extends StatelessWidget {
  final WritingMode mode;
  final int userStrokeCount;
  final double playbackProgress;
  final int totalStrokes;

  const _StrokeCounterBadge({
    required this.mode,
    required this.userStrokeCount,
    required this.playbackProgress,
    required this.totalStrokes,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = mode == WritingMode.watch
        ? playbackProgress.ceil().clamp(0, totalStrokes)
        : userStrokeCount;
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
            color: AppColors.heather.withValues(alpha: 0.45),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Text(
            '$current / $totalStrokes nét',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
