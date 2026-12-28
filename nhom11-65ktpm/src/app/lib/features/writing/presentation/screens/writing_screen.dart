import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

import '../../../../core/contracts/contracts.dart';
import '../../../../core/storage/database_helper.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/glass.dart';
import '../../domain/stroke_matcher.dart';
import '../painters/hanzi_canvas_painter.dart';
import '../widgets/hanzi_writing_canvas.dart';
import '../writing_providers.dart';

final RegExp _cjkCharPattern = RegExp(
  r'[\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff]',
);

class WritingScreen extends ConsumerStatefulWidget {
  final String? initialHanzi;

  const WritingScreen({super.key, this.initialHanzi});

  @override
  ConsumerState<WritingScreen> createState() => _WritingScreenState();
}

class _WritingScreenState extends ConsumerState<WritingScreen>
    with TickerProviderStateMixin {
  WritingMode _mode = WritingMode.watch;
  CalligraphyGridStyle _gridStyle = CalligraphyGridStyle.mi;

  String? _selectedHanzi;
  String? _lastAnimatedKey;

  /// Completed strokes in normalized 1024x1024 screen coordinates.
  final List<List<Offset>> _userStrokes = [];
  List<Offset> _activeStroke = [];
  int? _hintStrokeIndex;

  final StrokeMatcher _strokeMatcher = const StrokeMatcher();
  int _wrongStrokes = 0;
  int _hintsUsed = 0;
  final List<Map<String, dynamic>> _strokeErrors = [];
  DateTime? _attemptStartedAt;
  String? _feedbackMessage;
  bool _feedbackIsError = false;
  double? _completedScore;
  bool _attemptRecorded = false;

  late final AnimationController _playbackController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  late final AnimationController _hintController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void initState() {
    super.initState();
    _playbackController.addStatusListener((status) {
      if (mounted &&
          (status == AnimationStatus.completed ||
              status == AnimationStatus.dismissed)) {
        setState(() {});
      }
    });
  }

  @override
  void didUpdateWidget(covariant WritingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialHanzi != oldWidget.initialHanzi) {
      _selectedHanzi = null;
      _lastAnimatedKey = null;
      _clearDrawingState();
    }
  }

  @override
  void dispose() {
    _playbackController.dispose();
    _hintController.dispose();
    super.dispose();
  }

  List<String> _extractInitialCandidates(List<String> available) {
    final raw = widget.initialHanzi;
    if (raw == null || raw.isEmpty) return const [];
    final availableSet = available.toSet();
    final seen = <String>{};
    final result = <String>[];
    for (final match in _cjkCharPattern.allMatches(raw)) {
      final ch = match.group(0)!;
      if (availableSet.contains(ch) && seen.add(ch)) {
        result.add(ch);
      }
    }
    return result;
  }

  String _resolveSelected(List<String> available) {
    if (_selectedHanzi != null && available.contains(_selectedHanzi)) {
      return _selectedHanzi!;
    }
    final candidates = _extractInitialCandidates(available);
    final resolved = candidates.isNotEmpty ? candidates.first : available.first;
    _selectedHanzi = resolved;
    return resolved;
  }

  List<String> _orderedStripCharacters(List<String> available) {
    final candidates = _extractInitialCandidates(available);
    if (candidates.isEmpty) return available;
    final prioritized = candidates.toSet();
    return [
      ...candidates,
      for (final ch in available)
        if (!prioritized.contains(ch)) ch,
    ];
  }

  void _clearDrawingState() {
    _userStrokes.clear();
    _activeStroke = [];
    _hintStrokeIndex = null;
    _hintController.reset();
    _wrongStrokes = 0;
    _hintsUsed = 0;
    _strokeErrors.clear();
    _attemptStartedAt = null;
    _feedbackMessage = null;
    _feedbackIsError = false;
    _completedScore = null;
    _attemptRecorded = false;
  }

  void _selectCharacter(String hanzi) {
    if (_selectedHanzi == hanzi) return;
    setState(() {
      _selectedHanzi = hanzi;
      _lastAnimatedKey = null;
      _clearDrawingState();
    });
  }

  void _selectNextCharacter(List<String> stripCharacters, String current) {
    if (stripCharacters.isEmpty) return;
    final index = stripCharacters.indexOf(current);
    final next = index >= 0 && index + 1 < stripCharacters.length
        ? stripCharacters[index + 1]
        : stripCharacters.first;
    if (next == current) {
      _clearAllStrokes();
    } else {
      _selectCharacter(next);
    }
  }

  void _setMode(WritingMode nextMode, HanziStrokes? strokes) {
    if (_mode == nextMode) return;
    setState(() {
      _mode = nextMode;
      _clearDrawingState();
      if (nextMode == WritingMode.watch && strokes != null) {
        _lastAnimatedKey = '${strokes.hanzi}:${nextMode.name}';
        _startPlayback(strokes.strokeCount);
      } else {
        _playbackController.stop();
        _lastAnimatedKey = null;
      }
    });
  }

  void _startPlayback(int strokeCount) {
    final count = math.max(1, strokeCount);
    _playbackController.duration = Duration(milliseconds: count * 750);
    _playbackController.forward(from: 0);
  }

  void _togglePlayPause(int strokeCount) {
    setState(() {
      if (_playbackController.isAnimating) {
        _playbackController.stop();
      } else if (_playbackController.isCompleted ||
          _playbackController.value >= 1.0) {
        _startPlayback(strokeCount);
      } else {
        _playbackController.forward();
      }
    });
  }

  void _replayPlayback(int strokeCount) {
    setState(() {
      _startPlayback(strokeCount);
    });
  }

  void _handleStrokeStart(Offset normalized, HanziStrokes? strokes) {
    if (_mode == WritingMode.watch ||
        strokes == null ||
        _completedScore != null ||
        _userStrokes.length >= strokes.strokeCount) {
      return;
    }
    _attemptStartedAt ??= DateTime.now();
    setState(() {
      _hintStrokeIndex = null;
      _hintController.reset();
      _feedbackMessage = null;
      _feedbackIsError = false;
      _activeStroke = [normalized];
    });
  }

  void _handleStrokeUpdate(Offset normalized) {
    if (_activeStroke.isEmpty) return;
    final last = _activeStroke.last;
    if ((normalized - last).distance < 2.0) return;
    setState(() {
      _activeStroke = [..._activeStroke, normalized];
    });
  }

  void _handleStrokeEnd(HanziStrokes? strokes, String hanzi) {
    if (_activeStroke.isEmpty) return;
    if (_mode == WritingMode.watch ||
        strokes == null ||
        _completedScore != null ||
        _userStrokes.length >= strokes.strokeCount) {
      setState(() {
        _activeStroke = [];
      });
      return;
    }

    final expectedIndex = _userStrokes.length;
    final match = _strokeMatcher.matchStroke(
      userStroke: _activeStroke,
      strokes: strokes,
      expectedIndex: expectedIndex,
    );

    if (match.isMatch) {
      final completedStroke = List<Offset>.unmodifiable(_activeStroke);
      double? finishedScore;
      List<Map<String, dynamic>>? errorsSnapshot;
      setState(() {
        _userStrokes.add(completedStroke);
        _activeStroke = [];
        _hintStrokeIndex = null;
        _hintController.reset();
        _feedbackMessage = null;
        _feedbackIsError = false;
        if (_userStrokes.length >= strokes.strokeCount) {
          finishedScore = StrokeMatcher.scoreCharacter(
            strokes.strokeCount,
            _wrongStrokes,
            _hintsUsed,
          );
          _completedScore = finishedScore;
          if (!_attemptRecorded) {
            _attemptRecorded = true;
            errorsSnapshot = [
              for (final err in _strokeErrors) Map<String, dynamic>.from(err),
            ];
          }
        }
      });

      if (finishedScore != null && errorsSnapshot != null) {
        unawaited(
          _recordCompletedAttempt(
            hanzi: hanzi,
            mode: _mode,
            wrongStrokes: _wrongStrokes,
            hintsUsed: _hintsUsed,
            score: finishedScore!,
            strokeErrors: errorsSnapshot!,
          ),
        );
      }
      return;
    }

    final errorMessage = switch (match.status) {
      StrokeMatchStatus.wrongDirection => 'Sai hướng nét!',
      StrokeMatchStatus.wrongOrder => 'Sai thứ tự nét!',
      StrokeMatchStatus.offPath => 'Nét chưa khớp mẫu, thử lại!',
      StrokeMatchStatus.matched => null,
    };

    setState(() {
      _activeStroke = [];
      _wrongStrokes++;
      _strokeErrors.add({
        'stroke': expectedIndex,
        'error': match.errorCode ?? 'off_path',
      });
      _feedbackMessage = errorMessage;
      _feedbackIsError = true;
      _hintStrokeIndex = expectedIndex;
    });
    _hintController.forward(from: 0);
  }

  Future<void> _recordCompletedAttempt({
    required String hanzi,
    required WritingMode mode,
    required int wrongStrokes,
    required int hintsUsed,
    required double score,
    required List<Map<String, dynamic>> strokeErrors,
  }) async {
    final startedAt = _attemptStartedAt;
    final durationMs = startedAt == null
        ? 0
        : DateTime.now()
            .difference(startedAt)
            .inMilliseconds
            .clamp(0, 14400000);
    final durationSec = (durationMs ~/ 1000).clamp(0, 14400);
    final now = DateTime.now().toUtc();
    final attemptId = newUuid();

    final progress = ref.read(progressServiceProvider);
    final outbox = ref.read(outboxProvider);
    final dbHelper = ref.read(databaseProvider);

    try {
      await progress.record(
        LearningEvent(
          type: LearningEventType.characterWritten,
          xp: 2,
          durationSec: durationSec,
          score: score,
          refId: hanzi,
          data: {
            'mode': mode.name,
            'wrong_strokes': wrongStrokes,
            'hints': hintsUsed,
          },
        ),
      );
    } catch (error) {
      debugPrint('WritingScreen: không ghi được sự kiện học tập ($error)');
    }

    try {
      await outbox.enqueue(
        OutboxItem(
          id: attemptId,
          kind: 'writing_attempt',
          createdAt: now,
          payload: {
            'id': attemptId,
            'hanzi': hanzi,
            'mode': mode.name,
            'wrong_strokes': wrongStrokes,
            'hints_used': hintsUsed,
            'score': score,
            'duration_ms': durationMs,
            'stroke_errors': strokeErrors,
            'created_at': now.toIso8601String(),
          },
        ),
      );
    } catch (error) {
      debugPrint('WritingScreen: không đưa được writing_attempt vào outbox ($error)');
    }

    try {
      final db = await dbHelper.openIfAvailable();
      if (db != null) {
        await db.insert(
          'local_writing_attempts',
          {
            'id': attemptId,
            'hanzi': hanzi,
            'mode': mode.name,
            'wrong_strokes': wrongStrokes,
            'hints_used': hintsUsed,
            'score': score,
            'duration_ms': durationMs,
            'stroke_errors':
                strokeErrors.isEmpty ? null : jsonEncode(strokeErrors),
            'created_at': now.toIso8601String(),
          },
          conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
        );
      }
    } catch (error) {
      debugPrint('WritingScreen: không lưu được local_writing_attempts ($error)');
    }
  }

  void _undoLastStroke() {
    if (_userStrokes.isEmpty) return;
    setState(() {
      _userStrokes.removeLast();
      _hintStrokeIndex = null;
      _hintController.reset();
      _feedbackMessage = null;
      _feedbackIsError = false;
      _completedScore = null;
    });
  }

  void _clearAllStrokes() {
    if (_userStrokes.isEmpty &&
        _hintStrokeIndex == null &&
        _wrongStrokes == 0 &&
        _feedbackMessage == null &&
        _completedScore == null) {
      return;
    }
    setState(() {
      _clearDrawingState();
    });
  }

  void _showNextStrokeHint(HanziStrokes? strokes) {
    if (strokes == null ||
        strokes.strokeCount == 0 ||
        _completedScore != null) {
      return;
    }
    final nextIndex = _userStrokes.length < strokes.strokeCount
        ? _userStrokes.length
        : 0;
    setState(() {
      _hintsUsed++;
      _hintStrokeIndex = nextIndex;
    });
    _hintController.forward(from: 0);
  }

  Future<void> _openCharacterPicker(
    BuildContext context,
    List<String> available,
    String selected,
  ) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _CharacterPickerSheet(
        characters: available,
        selected: selected,
      ),
    );
    if (picked != null && mounted) {
      _selectCharacter(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final availableAsync = ref.watch(availableHanziProvider);

    return GlassScaffold(
      appBar: const GlassAppBar(title: Text('Luyện Viết Hán Tự')),
      body: availableAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _WritingMessageView(
          icon: CupertinoIcons.exclamationmark_triangle,
          title: 'Không tải được dữ liệu nét chữ',
          message: '$error',
          action: GlassButton(
            label: 'Thử lại',
            icon: Icons.refresh_rounded,
            prominent: true,
            onPressed: () => ref.invalidate(availableHanziProvider),
          ),
        ),
        data: (available) {
          if (available.isEmpty) {
            return const _WritingMessageView(
              icon: Icons.brush_outlined,
              title: 'Chưa có chữ Hán nào',
              message: 'Kho nét chữ hiện đang trống.',
            );
          }

          final selected = _resolveSelected(available);
          final stripCharacters = _orderedStripCharacters(available);
          final strokesAsync = ref.watch(hanziStrokesProvider(selected));
          final pinyinAsync = ref.watch(hanziPinyinProvider(selected));

          return strokesAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => _WritingMessageView(
              icon: CupertinoIcons.exclamationmark_triangle,
              title: 'Không tải được nét chữ "$selected"',
              message: '$error',
              action: GlassButton(
                label: 'Thử lại',
                icon: Icons.refresh_rounded,
                prominent: true,
                onPressed: () => ref.invalidate(hanziStrokesProvider(selected)),
              ),
            ),
            data: (strokes) {
              if (_mode == WritingMode.watch && strokes != null) {
                final animKey = '${strokes.hanzi}:${_mode.name}';
                if (_lastAnimatedKey != animKey) {
                  _lastAnimatedKey = animKey;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && _mode == WritingMode.watch) {
                      _startPlayback(strokes.strokeCount);
                    }
                  });
                }
              }

              return Builder(
                builder: (context) {
                  final pad = MediaQuery.paddingOf(context);
                  return Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      pad.top + 8,
                      16,
                      pad.bottom + 12,
                    ),
                    child: LayoutBuilder(
                      builder: (context, viewport) {
                        final compact = viewport.maxHeight < 480;
                        final header = _CharacterHeaderCard(
                          hanzi: selected,
                          pinyinAsync: pinyinAsync,
                          strokeCount: strokes?.strokeCount ?? 0,
                          onSpeak: () =>
                              ref.read(ttsServiceProvider).speak(selected),
                          onOpenPicker: () => _openCharacterPicker(
                            context,
                            available,
                            selected,
                          ),
                        );
                        final strip = _CharacterStrip(
                          characters: stripCharacters,
                          selected: selected,
                          onSelect: _selectCharacter,
                        );
                        final modeRow = _ModeAndGridBar(
                          mode: _mode,
                          gridStyle: _gridStyle,
                          onModeChanged: (m) => _setMode(m, strokes),
                          onToggleGrid: () {
                            setState(() {
                              _gridStyle = _gridStyle == CalligraphyGridStyle.mi
                                  ? CalligraphyGridStyle.tian
                                  : CalligraphyGridStyle.mi;
                            });
                          },
                        );

                        Widget buildCanvas(double maxSide) {
                          if (strokes == null) {
                            return SizedBox.square(
                              dimension: maxSide,
                              child: const _WritingMessageView(
                                icon: Icons.brush_outlined,
                                title: 'Chưa có dữ liệu nét',
                                message:
                                    'Chữ này chưa có trong bộ nét chữ hiện tại.',
                              ),
                            );
                          }
                          return AnimatedBuilder(
                            animation: Listenable.merge([
                              _playbackController,
                              _hintController,
                            ]),
                            builder: (context, _) {
                              final progress =
                                  _playbackController.value * strokes.strokeCount;
                              final hintCurve = CurvedAnimation(
                                parent: _hintController,
                                curve: Curves.easeOutCubic,
                              ).value;
                              return SizedBox.square(
                                dimension: maxSide,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    HanziWritingCanvas(
                                      hanziStrokes: strokes,
                                      mode: _mode,
                                      gridStyle: _gridStyle,
                                      playbackProgress: progress,
                                      userStrokes: _userStrokes,
                                      activeStroke: _activeStroke,
                                      hintStrokeIndex: _hintStrokeIndex,
                                      hintProgress: _hintStrokeIndex == null
                                          ? 0.0
                                          : hintCurve,
                                      onStrokeStart: (pt) =>
                                          _handleStrokeStart(pt, strokes),
                                      onStrokeUpdate: _handleStrokeUpdate,
                                      onStrokeEnd: () =>
                                          _handleStrokeEnd(strokes, selected),
                                    ),
                                    if (_feedbackMessage != null &&
                                        _completedScore == null)
                                      Positioned(
                                        left: 12,
                                        right: 12,
                                        bottom: 12,
                                        child: IgnorePointer(
                                          child: Center(
                                            child: _StrokeFeedbackBanner(
                                              key: const Key('writing-feedback'),
                                              message: _feedbackMessage!,
                                              isError: _feedbackIsError,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
                          );
                        }

                        final Widget controls =
                            _mode != WritingMode.watch &&
                                _completedScore != null
                            ? _WritingCompletionBar(
                                score: _completedScore!,
                                wrongStrokes: _wrongStrokes,
                                hintsUsed: _hintsUsed,
                                onRetry: _clearAllStrokes,
                                onNext: () => _selectNextCharacter(
                                  stripCharacters,
                                  selected,
                                ),
                              )
                            : _WritingControlsBar(
                                mode: _mode,
                                hasStrokes:
                                    strokes != null && strokes.strokeCount > 0,
                                canUndo: _userStrokes.isNotEmpty,
                                isPlaying: _playbackController.isAnimating,
                                onPlayPause: strokes == null
                                    ? null
                                    : () => _togglePlayPause(
                                        strokes.strokeCount,
                                      ),
                                onReplay: strokes == null
                                    ? null
                                    : () => _replayPlayback(
                                        strokes.strokeCount,
                                      ),
                                onStartTrace: () =>
                                    _setMode(WritingMode.trace, strokes),
                                onUndo: _undoLastStroke,
                                onClear: _clearAllStrokes,
                                onHint: () => _showNextStrokeHint(strokes),
                              );

                        // Điện thoại xoay ngang: bảng viết bên trái, điều khiển bên phải.
                        if (compact && viewport.maxWidth > viewport.maxHeight * 1.4) {
                          return Row(
                            children: [
                              buildCanvas(
                                math.min(viewport.maxHeight, viewport.maxWidth * 0.45),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Center(
                                  child: SingleChildScrollView(
                                    child: Column(
                                      children: [
                                        header,
                                        const SizedBox(height: 8),
                                        strip,
                                        const SizedBox(height: 8),
                                        modeRow,
                                        const SizedBox(height: 12),
                                        controls,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        }

                        if (compact) {
                          return SingleChildScrollView(
                            child: Column(
                              children: [
                                header,
                                const SizedBox(height: 8),
                                strip,
                                const SizedBox(height: 8),
                                modeRow,
                                const SizedBox(height: 10),
                                Center(
                                  child: buildCanvas(
                                    math.min(viewport.maxWidth, 240.0),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                controls,
                              ],
                            ),
                          );
                        }

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            header,
                            const SizedBox(height: 8),
                            strip,
                            const SizedBox(height: 8),
                            modeRow,
                            const SizedBox(height: 10),
                            Expanded(
                              child: Center(
                                child: LayoutBuilder(
                                  builder: (context, box) {
                                    final side = math
                                        .min(box.maxWidth, box.maxHeight)
                                        .clamp(160.0, 600.0);
                                    return buildCanvas(side);
                                  },
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            controls,
                          ],
                        );
                      },
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _CharacterHeaderCard extends StatelessWidget {
  final String hanzi;
  final AsyncValue<String> pinyinAsync;
  final int strokeCount;
  final VoidCallback onSpeak;
  final VoidCallback onOpenPicker;

  const _CharacterHeaderCard({
    required this.hanzi,
    required this.pinyinAsync,
    required this.strokeCount,
    required this.onSpeak,
    required this.onOpenPicker,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final pinyinText = pinyinAsync.when(
      data: (value) {
        final trimmed = value.trim();
        return (trimmed.isEmpty || trimmed == '?') ? '—' : trimmed;
      },
      loading: () => '...',
      error: (_, _) => '—',
    );

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.heather.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
              border: Border.all(
                color: AppColors.heather.withValues(alpha: 0.4),
              ),
            ),
            child: SizedBox(
              width: 52,
              height: 52,
              child: Center(
                child: Text(
                  hanzi,
                  key: const Key('writing-current-hanzi'),
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  pinyinText,
                  key: const Key('writing-pinyin'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.heather,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$strokeCount nét · Thứ tự nét chuẩn',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          GlassIconButton(
            key: const Key('writing-tts'),
            icon: Icons.volume_up_rounded,
            tooltip: 'Nghe phát âm',
            tint: AppColors.heather.withValues(alpha: 0.18),
            iconColor: AppColors.heather,
            onPressed: onSpeak,
          ),
          const SizedBox(width: 8),
          GlassIconButton(
            key: const Key('writing-picker-btn'),
            icon: Icons.grid_view_rounded,
            tooltip: 'Chọn chữ Hán',
            onPressed: onOpenPicker,
          ),
        ],
      ),
    );
  }
}

class _CharacterStrip extends StatelessWidget {
  final List<String> characters;
  final String selected;
  final ValueChanged<String> onSelect;

  const _CharacterStrip({
    required this.characters,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SizedBox(
      height: 44,
      child: ListView.separated(
        key: const Key('writing-char-strip'),
        scrollDirection: Axis.horizontal,
        itemCount: characters.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final ch = characters[index];
          final isSelected = ch == selected;
          return Pressable(
            onTap: () => onSelect(ch),
            pressedScale: 0.92,
            semanticLabel: 'Chọn chữ $ch',
            child: GlassSurface(
              borderRadius: BorderRadius.circular(100),
              shadow: false,
              tint: isSelected
                  ? AppColors.heather.withValues(alpha: 0.24)
                  : null,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Container(
                constraints: const BoxConstraints(minWidth: 16, minHeight: 44),
                alignment: Alignment.center,
                child: Text(
                  ch,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: isSelected ? AppColors.heather : scheme.onSurface,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ModeAndGridBar extends StatelessWidget {
  final WritingMode mode;
  final CalligraphyGridStyle gridStyle;
  final ValueChanged<WritingMode> onModeChanged;
  final VoidCallback onToggleGrid;

  const _ModeAndGridBar({
    required this.mode,
    required this.gridStyle,
    required this.onModeChanged,
    required this.onToggleGrid,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    Widget modePill(WritingMode item, String label, Key key) {
      final active = mode == item;
      return Expanded(
        child: Pressable(
          key: key,
          onTap: () => onModeChanged(item),
          pressedScale: 0.95,
          semanticLabel: label,
          child: GlassSurface(
            borderRadius: BorderRadius.circular(100),
            shadow: false,
            tint: active ? AppColors.heather.withValues(alpha: 0.24) : null,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontSize: 13,
                  color: active ? AppColors.heather : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      );
    }

    final gridLabel = gridStyle == CalligraphyGridStyle.mi ? '米' : '田';

    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              modePill(
                WritingMode.watch,
                'Xem',
                const Key('writing-mode-watch'),
              ),
              const SizedBox(width: 8),
              modePill(
                WritingMode.trace,
                'Tô',
                const Key('writing-mode-trace'),
              ),
              const SizedBox(width: 8),
              modePill(
                WritingMode.free,
                'Viết tự do',
                const Key('writing-mode-free'),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Tooltip(
          message: 'Đổi lưới ô chữ (米 / 田)',
          child: Pressable(
            key: const Key('writing-grid-toggle'),
            onTap: onToggleGrid,
            pressedScale: 0.9,
            semanticLabel: 'Đổi lưới ô chữ',
            child: GlassSurface(
              borderRadius: BorderRadius.circular(100),
              shadow: false,
              tint: AppColors.heather.withValues(alpha: 0.16),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(
                gridLabel,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: AppColors.heather,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _WritingControlsBar extends StatelessWidget {
  final WritingMode mode;
  final bool hasStrokes;
  final bool canUndo;
  final bool isPlaying;
  final VoidCallback? onPlayPause;
  final VoidCallback? onReplay;
  final VoidCallback onStartTrace;
  final VoidCallback onUndo;
  final VoidCallback onClear;
  final VoidCallback onHint;

  const _WritingControlsBar({
    required this.mode,
    required this.hasStrokes,
    required this.canUndo,
    required this.isPlaying,
    required this.onPlayPause,
    required this.onReplay,
    required this.onStartTrace,
    required this.onUndo,
    required this.onClear,
    required this.onHint,
  });

  @override
  Widget build(BuildContext context) {
    if (mode == WritingMode.watch) {
      return Row(
        children: [
          GlassIconButton(
            key: const Key('writing-play-pause'),
            icon: isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
            tooltip: isPlaying ? 'Tạm dừng' : 'Phát',
            size: 48,
            tint: AppColors.heather.withValues(alpha: 0.2),
            iconColor: AppColors.heather,
            onPressed: onPlayPause,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GlassButton(
              key: const Key('writing-replay'),
              label: 'Xem lại',
              icon: Icons.replay_rounded,
              expand: true,
              onPressed: onReplay,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GlassButton(
              key: const Key('writing-start-trace'),
              label: 'Tập tô',
              icon: Icons.brush_outlined,
              prominent: true,
              expand: true,
              onPressed: onStartTrace,
            ),
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(
          child: GlassButton(
            key: const Key('writing-undo'),
            label: 'Hoàn tác',
            icon: Icons.undo_rounded,
            expand: true,
            onPressed: canUndo ? onUndo : null,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: GlassButton(
            key: const Key('writing-clear'),
            label: 'Xoá hết',
            icon: Icons.delete_outline_rounded,
            expand: true,
            onPressed: canUndo ? onClear : null,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: GlassButton(
            key: const Key('writing-hint'),
            label: 'Gợi ý',
            icon: Icons.lightbulb_outline_rounded,
            prominent: true,
            expand: true,
            onPressed: hasStrokes ? onHint : null,
          ),
        ),
      ],
    );
  }
}

class _CharacterPickerSheet extends StatefulWidget {
  final List<String> characters;
  final String selected;

  const _CharacterPickerSheet({
    required this.characters,
    required this.selected,
  });

  @override
  State<_CharacterPickerSheet> createState() => _CharacterPickerSheetState();
}

class _CharacterPickerSheetState extends State<_CharacterPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final filtered = _query.trim().isEmpty
        ? widget.characters
        : widget.characters
            .where((ch) => ch.contains(_query.trim()))
            .toList();

    return FractionallySizedBox(
      heightFactor: 0.72,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: GlassSurface(
          thick: true,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppTheme.radiusLarge),
          ),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Chọn Chữ Hán (${widget.characters.length})',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  GlassIconButton(
                    icon: CupertinoIcons.xmark,
                    tooltip: 'Đóng',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                decoration: const InputDecoration(
                  hintText: 'Tìm chữ Hán...',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          'Không tìm thấy chữ phù hợp',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : GridView.builder(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 64,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final ch = filtered[index];
                          final isSelected = ch == widget.selected;
                          return Pressable(
                            onTap: () => Navigator.of(context).pop(ch),
                            pressedScale: 0.9,
                            child: GlassSurface(
                              shadow: false,
                              borderRadius: BorderRadius.circular(
                                AppTheme.radiusSmall,
                              ),
                              tint: isSelected
                                  ? AppColors.heather.withValues(alpha: 0.28)
                                  : null,
                              child: Center(
                                child: Text(
                                  ch,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    color: isSelected
                                        ? AppColors.heather
                                        : scheme.onSurface,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WritingMessageView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const _WritingMessageView({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: GlassCard(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CookieIcon(icon: icon, color: AppColors.heather, size: 72),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (action != null) ...[
                const SizedBox(height: 16),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StrokeFeedbackBanner extends StatelessWidget {
  final String message;
  final bool isError;

  const _StrokeFeedbackBanner({
    super.key,
    required this.message,
    required this.isError,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bg = isError
        ? scheme.errorContainer.withValues(alpha: 0.92)
        : scheme.tertiaryContainer.withValues(alpha: 0.92);
    final fg = isError ? scheme.onErrorContainer : scheme.onTertiaryContainer;

    return GlassSurface(
      thick: true,
      shadowScale: 0.5,
      borderRadius: BorderRadius.circular(100),
      tint: bg,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isError ? Icons.warning_amber_rounded : Icons.check_circle_outline,
            size: 16,
            color: fg,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              message,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: fg,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WritingCompletionBar extends StatelessWidget {
  final double score;
  final int wrongStrokes;
  final int hintsUsed;
  final VoidCallback onRetry;
  final VoidCallback onNext;

  const _WritingCompletionBar({
    required this.score,
    required this.wrongStrokes,
    required this.hintsUsed,
    required this.onRetry,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final roundedScore = score.round();

    return GlassCard(
      key: const Key('writing-completion-card'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      tint: scheme.tertiary.withValues(alpha: 0.14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                Icons.check_circle_rounded,
                color: scheme.tertiary,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Hoàn thành!',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                    Text(
                      'Sai: $wrongStrokes · Gợi ý: $hintsUsed',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              GlassSurface(
                shadow: false,
                borderRadius: BorderRadius.circular(100),
                tint: scheme.primary.withValues(alpha: 0.16),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Text(
                  '$roundedScore/100 điểm',
                  key: const Key('writing-score'),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: GlassButton(
                  key: const Key('writing-retry'),
                  label: 'Viết lại',
                  icon: Icons.replay_rounded,
                  expand: true,
                  onPressed: onRetry,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GlassButton(
                  key: const Key('writing-next-char'),
                  label: 'Chữ tiếp theo',
                  icon: Icons.arrow_forward_rounded,
                  prominent: true,
                  expand: true,
                  onPressed: onNext,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
