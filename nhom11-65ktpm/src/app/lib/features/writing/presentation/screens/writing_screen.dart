import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/contracts/contracts.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/glass.dart';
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

  /// Completed strokes in normalized 1024x1024 screen coordinates so Wave 2 (#27)
  /// can plug directly into stroke verification.
  final List<List<Offset>> _userStrokes = [];
  List<Offset> _activeStroke = [];
  int? _hintStrokeIndex;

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
  }

  void _selectCharacter(String hanzi) {
    if (_selectedHanzi == hanzi) return;
    setState(() {
      _selectedHanzi = hanzi;
      _lastAnimatedKey = null;
      _clearDrawingState();
    });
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

  void _handleStrokeStart(Offset normalized) {
    setState(() {
      _hintStrokeIndex = null;
      _hintController.reset();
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

  void _handleStrokeEnd() {
    if (_activeStroke.isEmpty) return;
    setState(() {
      _userStrokes.add(List<Offset>.unmodifiable(_activeStroke));
      _activeStroke = [];
    });
  }

  void _undoLastStroke() {
    if (_userStrokes.isEmpty) return;
    setState(() {
      _userStrokes.removeLast();
      _hintStrokeIndex = null;
      _hintController.reset();
    });
  }

  void _clearAllStrokes() {
    if (_userStrokes.isEmpty && _hintStrokeIndex == null) return;
    setState(() {
      _clearDrawingState();
    });
  }

  void _showNextStrokeHint(HanziStrokes? strokes) {
    if (strokes == null || strokes.strokeCount == 0) return;
    final nextIndex = _userStrokes.length < strokes.strokeCount
        ? _userStrokes.length
        : 0;
    setState(() {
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
                                child: HanziWritingCanvas(
                                  hanziStrokes: strokes,
                                  mode: _mode,
                                  gridStyle: _gridStyle,
                                  playbackProgress: progress,
                                  userStrokes: _userStrokes,
                                  activeStroke: _activeStroke,
                                  hintStrokeIndex: _hintStrokeIndex,
                                  hintProgress:
                                      _hintStrokeIndex == null ? 0.0 : hintCurve,
                                  onStrokeStart: _handleStrokeStart,
                                  onStrokeUpdate: _handleStrokeUpdate,
                                  onStrokeEnd: _handleStrokeEnd,
                                ),
                              );
                            },
                          );
                        }

                        final controls = _WritingControlsBar(
                          mode: _mode,
                          hasStrokes: strokes != null && strokes.strokeCount > 0,
                          canUndo: _userStrokes.isNotEmpty,
                          isPlaying: _playbackController.isAnimating,
                          onPlayPause: strokes == null
                              ? null
                              : () => _togglePlayPause(strokes.strokeCount),
                          onReplay: strokes == null
                              ? null
                              : () => _replayPlayback(strokes.strokeCount),
                          onStartTrace: () =>
                              _setMode(WritingMode.trace, strokes),
                          onUndo: _undoLastStroke,
                          onClear: _clearAllStrokes,
                          onHint: () => _showNextStrokeHint(strokes),
                        );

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
                                        .clamp(160.0, 440.0);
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
