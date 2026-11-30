import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/contracts/contracts.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/glass.dart';
import '../../data/stage_quiz_repository.dart';
import '../../domain/stage_quiz_evaluator.dart';
import '../stage_quiz_providers.dart';

class StageQuizScreen extends ConsumerWidget {
  final int nodeId;
  final String stageLevel;
  final String? stageTitle;
  final Duration duration;

  const StageQuizScreen({
    super.key,
    required this.nodeId,
    this.stageLevel = 'HSK1',
    this.stageTitle,
    this.duration = const Duration(minutes: 8),
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final normalizedLevel = StageQuizRepository.normalizeLevel(stageLevel);
    final resolvedTitle = (stageTitle != null && stageTitle!.trim().isNotEmpty)
        ? stageTitle!.trim()
        : 'Kiểm Tra Cuối Chặng $normalizedLevel';
    final questionsAsync = ref.watch(stageQuizQuestionsProvider(normalizedLevel));

    return GlassScaffold(
      appBar: GlassAppBar(
        title: Text(resolvedTitle, overflow: TextOverflow.ellipsis),
      ),
      body: questionsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _StageQuizErrorState(
          message: 'Không tải được đề kiểm tra chặng.\n$error',
          onRetry: () =>
              ref.invalidate(stageQuizQuestionsProvider(normalizedLevel)),
        ),
        data: (questions) {
          if (questions.isEmpty) {
            return _StageQuizErrorState(
              message: 'Chưa có câu hỏi cho bài kiểm tra chặng này.',
              onRetry: () =>
                  ref.invalidate(stageQuizQuestionsProvider(normalizedLevel)),
            );
          }
          return _StageQuizBody(
            nodeId: nodeId,
            stageLevel: normalizedLevel,
            stageTitle: resolvedTitle,
            questions: questions,
            duration: duration,
          );
        },
      ),
    );
  }
}

class _StageQuizBody extends ConsumerStatefulWidget {
  final int nodeId;
  final String stageLevel;
  final String stageTitle;
  final List<QuizQuestion> questions;
  final Duration duration;

  const _StageQuizBody({
    required this.nodeId,
    required this.stageLevel,
    required this.stageTitle,
    required this.questions,
    required this.duration,
  });

  @override
  ConsumerState<_StageQuizBody> createState() => _StageQuizBodyState();
}

class _StageQuizBodyState extends ConsumerState<_StageQuizBody> {
  Timer? _timer;
  late int _totalSeconds;
  late int _remainingSeconds;
  late DateTime _startedAt;
  int _currentIndex = 0;
  final Map<String, int> _answers = {};
  bool _submitting = false;
  bool _submitted = false;
  bool _timedOut = false;
  StageQuizEvaluationResult? _evaluation;
  bool _serverSynced = false;
  int _elapsedSeconds = 0;

  QuizQuestion get _question => widget.questions[_currentIndex];
  int? get _selectedIndex => _answers[_question.id];
  bool get _isLastQuestion => _currentIndex == widget.questions.length - 1;

  int get _warningThresholdSeconds => _totalSeconds <= 60
      ? math.max(1, (_totalSeconds * 0.4).ceil())
      : 60;

  bool get _isLowTime => _remainingSeconds <= _warningThresholdSeconds;

  @override
  void initState() {
    super.initState();
    _initSession();
  }

  void _initSession() {
    _timer?.cancel();
    _totalSeconds = math.max(1, widget.duration.inSeconds);
    _remainingSeconds = _totalSeconds;
    _startedAt = DateTime.now();
    _currentIndex = 0;
    _answers.clear();
    _submitting = false;
    _submitted = false;
    _timedOut = false;
    _evaluation = null;
    _serverSynced = false;
    _elapsedSeconds = 0;
    _timer = Timer.periodic(const Duration(seconds: 1), _onTick);
  }

  void _onTick(Timer timer) {
    if (!mounted || _submitted || _submitting) {
      timer.cancel();
      return;
    }
    if (_remainingSeconds <= 1) {
      timer.cancel();
      setState(() {
        _remainingSeconds = 0;
        _timedOut = true;
      });
      unawaited(_submitQuiz());
      return;
    }
    setState(() {
      _remainingSeconds--;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final evaluation = _evaluation;
    if (evaluation != null) {
      return _StageQuizSummaryView(
        stageLevel: widget.stageLevel,
        stageTitle: widget.stageTitle,
        evaluation: evaluation,
        timedOut: _timedOut,
        elapsedSeconds: _elapsedSeconds,
        serverSynced: _serverSynced,
        pad: pad,
        onBackToRoadmap: () {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go(AppConstants.roadmapRoute);
          }
        },
        onRetake: _restart,
      );
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final question = _question;
    final selected = _selectedIndex;
    final progress = (_currentIndex + 1) / widget.questions.length;
    final timerColor = _isLowTime ? scheme.error : AppColors.sky;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, pad.top + 8, 16, pad.bottom + 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              GlassSurface(
                borderRadius: BorderRadius.circular(100),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                tint: AppColors.sky.withValues(alpha: 0.16),
                shadowScale: 0.4,
                child: Text(
                  '${question.level.labelVi} · Đã chọn ${_answers.length}/${widget.questions.length}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppColors.sky,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              GlassSurface(
                key: const Key('stage-quiz-timer-badge'),
                borderRadius: BorderRadius.circular(100),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                tint: timerColor.withValues(alpha: _isLowTime ? 0.2 : 0.14),
                shadowScale: 0.4,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      CupertinoIcons.timer,
                      size: 16,
                      color: timerColor,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _formatDuration(_remainingSeconds),
                      key: const Key('stage-quiz-timer'),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: timerColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_isLowTime) ...[
            const SizedBox(height: 10),
            GlassSurface(
              key: const Key('stage-quiz-low-time-warning'),
              borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              tint: AppColors.warningOrange.withValues(alpha: 0.18),
              shadowScale: 0.35,
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 18,
                    color: AppColors.warningOrange,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Sắp hết giờ! Bài làm sẽ tự động nộp khi đồng hồ về 00:00.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          ClipRSuperellipse(
            borderRadius: BorderRadius.circular(100),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: scheme.outlineVariant.withValues(alpha: 0.35),
              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.sky),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: widget.questions.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final q = widget.questions[index];
                final isCurrent = index == _currentIndex;
                final isAnswered = _answers.containsKey(q.id);
                final pillTint = isCurrent
                    ? scheme.primary.withValues(alpha: 0.85)
                    : (isAnswered
                          ? AppColors.olive.withValues(alpha: 0.18)
                          : null);
                final labelColor = isCurrent
                    ? scheme.onPrimary
                    : (isAnswered
                          ? AppColors.olive
                          : scheme.onSurfaceVariant);

                return Pressable(
                  onTap: _submitting ? null : () => _jumpTo(index),
                  pressedScale: 0.92,
                  semanticLabel: 'Câu ${index + 1}',
                  child: GlassSurface(
                    borderRadius: BorderRadius.circular(100),
                    tint: pillTint,
                    shadowScale: 0.3,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Center(
                      child: Text(
                        '${index + 1}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: labelColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          GlassCard(
            thick: true,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _iconForType(question.type),
                          size: 18,
                          color: AppColors.sky,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          question.type.labelVi,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: AppColors.sky,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Câu ${_currentIndex + 1} / ${widget.questions.length}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(question.promptVi, style: theme.textTheme.titleMedium),
                if (question.hasAudio) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Pressable(
                          onTap: () => _speak(question.ttsText!, slow: false),
                          semanticLabel: 'Nghe mẫu',
                          child: GlassSurface(
                            borderRadius: BorderRadius.circular(100),
                            tint: AppColors.sky.withValues(alpha: 0.2),
                            shadowScale: 0.5,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  CupertinoIcons.speaker_2_fill,
                                  size: 20,
                                  color: AppColors.sky,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Nghe mẫu',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: scheme.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Pressable(
                        onTap: () => _speak(question.ttsText!, slow: true),
                        semanticLabel: 'Nghe chậm',
                        child: GlassSurface(
                          borderRadius: BorderRadius.circular(100),
                          shadowScale: 0.5,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.slow_motion_video_rounded,
                                size: 20,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Chậm',
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (question.hanzi != null && question.hanzi!.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Text(
                    question.hanzi!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                ],
                if (question.pinyin != null && question.pinyin!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    question.pinyin!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (question.type == QuizQuestionType.readTf &&
              question.options.length == 2)
            Row(
              children: [
                for (var i = 0; i < 2; i++) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(
                    child: _TrueFalseOptionCard(
                      key: ValueKey('stage-quiz-tf-$i'),
                      label: question.options[i],
                      isTrueOption: i == 0,
                      isSelected: selected == i,
                      onTap: _submitting ? null : () => _selectOption(i),
                    ),
                  ),
                ],
              ],
            )
          else
            for (var i = 0; i < question.options.length; i++) ...[
              _StageQuizOptionTile(
                key: ValueKey('stage-quiz-option-$i'),
                label: question.options[i],
                index: i,
                isSelected: selected == i,
                onTap: _submitting ? null : () => _selectOption(i),
              ),
              const SizedBox(height: 10),
            ],
          const SizedBox(height: 18),
          Row(
            children: [
              if (_currentIndex > 0) ...[
                Expanded(
                  child: GlassButton(
                    label: 'Câu trước',
                    icon: Icons.arrow_back_rounded,
                    expand: true,
                    onPressed: _submitting ? null : _goPrevious,
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: _isLastQuestion
                    ? GlassButton(
                        label: _submitting ? 'Đang nộp bài…' : 'Nộp bài',
                        icon: Icons.check_rounded,
                        prominent: true,
                        expand: true,
                        onPressed: _submitting ? null : _submitQuiz,
                      )
                    : GlassButton(
                        label: 'Câu tiếp theo',
                        icon: Icons.arrow_forward_rounded,
                        prominent: true,
                        expand: true,
                        onPressed: _submitting ? null : _goNext,
                      ),
              ),
            ],
          ),
          if (!_isLastQuestion &&
              _answers.length == widget.questions.length) ...[
            const SizedBox(height: 10),
            GlassButton(
              label: _submitting ? 'Đang nộp bài…' : 'Nộp bài ngay',
              icon: Icons.check_rounded,
              expand: true,
              onPressed: _submitting ? null : _submitQuiz,
            ),
          ],
        ],
      ),
    );
  }

  IconData _iconForType(QuizQuestionType type) => switch (type) {
    QuizQuestionType.listenChoice => CupertinoIcons.headphones,
    QuizQuestionType.readTf => CupertinoIcons.doc_text,
    QuizQuestionType.hanziPinyin => CupertinoIcons.textformat_abc,
    QuizQuestionType.fillBlank => CupertinoIcons.pencil_ellipsis_rectangle,
  };

  Future<void> _speak(String text, {required bool slow}) async {
    await ref.read(ttsServiceProvider).speak(text, slow: slow);
  }

  void _selectOption(int index) {
    setState(() {
      _answers[_question.id] = index;
    });
  }

  void _jumpTo(int index) {
    if (index == _currentIndex) return;
    unawaited(ref.read(ttsServiceProvider).stop());
    setState(() {
      _currentIndex = index;
    });
  }

  void _goPrevious() {
    if (_currentIndex <= 0) return;
    _jumpTo(_currentIndex - 1);
  }

  void _goNext() {
    if (_isLastQuestion) return;
    _jumpTo(_currentIndex + 1);
  }

  Future<void> _submitQuiz() async {
    if (_submitting || _submitted) return;
    _timer?.cancel();
    setState(() {
      _submitting = true;
      _submitted = true;
    });

    try {
      await ref.read(ttsServiceProvider).stop();
    } catch (_) {}

    final elapsedSec = _timedOut
        ? _totalSeconds
        : DateTime.now()
              .difference(_startedAt)
              .inSeconds
              .clamp(0, _totalSeconds);
    final evaluation = StageQuizEvaluator.evaluate(widget.questions, _answers);

    try {
      await ref.read(progressServiceProvider).record(
        LearningEvent(
          type: LearningEventType.quizCompleted,
          refId: widget.nodeId.toString(),
          score: evaluation.scorePercent,
          durationSec: elapsedSec,
          xp: evaluation.xpEarned,
          data: {
            'passed': evaluation.passed,
            'stage_level': widget.stageLevel,
            'correct_count': evaluation.correctCount,
            'total_questions': evaluation.totalQuestions,
            'timed_out': _timedOut,
            'breakdown': evaluation.toBreakdownJson(),
          },
        ),
      );
    } catch (error) {
      debugPrint('Không ghi được sự kiện quiz_completed: $error');
    }

    var serverSynced = false;
    try {
      serverSynced = await ref
          .read(stageQuizRepositoryProvider)
          .submitStageCompletion(
            nodeId: widget.nodeId,
            score: evaluation.scorePercent,
          );
    } catch (error) {
      debugPrint('Không đồng bộ được kết quả kiểm tra chặng: $error');
    }

    if (serverSynced && mounted) {
      ref.invalidate(pathRepositoryProvider);
    }

    if (!mounted) return;
    setState(() {
      _submitting = false;
      _evaluation = evaluation;
      _serverSynced = serverSynced;
      _elapsedSeconds = elapsedSec;
    });
  }

  void _restart() {
    unawaited(ref.read(ttsServiceProvider).stop());
    setState(_initSession);
  }
}

class _TrueFalseOptionCard extends StatelessWidget {
  final String label;
  final bool isTrueOption;
  final bool isSelected;
  final VoidCallback? onTap;

  const _TrueFalseOptionCard({
    super.key,
    required this.label,
    required this.isTrueOption,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = isTrueOption ? AppColors.olive : scheme.error;
    final tint = isSelected ? accent.withValues(alpha: 0.22) : null;

    return Pressable(
      onTap: onTap,
      pressedScale: 0.96,
      semanticLabel: label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 84),
        child: GlassSurface(
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
          tint: tint,
          shadowScale: 0.6,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isTrueOption
                    ? Icons.check_circle_outline_rounded
                    : Icons.highlight_off_rounded,
                color: isSelected ? accent : scheme.onSurfaceVariant,
                size: 28,
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: isSelected ? accent : scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StageQuizOptionTile extends StatelessWidget {
  final String label;
  final int index;
  final bool isSelected;
  final VoidCallback? onTap;

  const _StageQuizOptionTile({
    super.key,
    required this.label,
    required this.index,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final prefix = String.fromCharCode(65 + index);

    return Pressable(
      onTap: onTap,
      pressedScale: 0.97,
      semanticLabel: '$prefix. $label',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: GlassSurface(
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
          tint: isSelected ? scheme.primary.withValues(alpha: 0.16) : null,
          shadowScale: 0.6,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(
                isSelected
                    ? Icons.radio_button_checked_rounded
                    : Icons.circle_outlined,
                color: isSelected ? scheme.primary : scheme.onSurfaceVariant,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '$prefix. $label',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StageQuizSummaryView extends StatelessWidget {
  final String stageLevel;
  final String stageTitle;
  final StageQuizEvaluationResult evaluation;
  final bool timedOut;
  final int elapsedSeconds;
  final bool serverSynced;
  final EdgeInsets pad;
  final VoidCallback onBackToRoadmap;
  final VoidCallback onRetake;

  const _StageQuizSummaryView({
    required this.stageLevel,
    required this.stageTitle,
    required this.evaluation,
    required this.timedOut,
    required this.elapsedSeconds,
    required this.serverSynced,
    required this.pad,
    required this.onBackToRoadmap,
    required this.onRetake,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final passed = evaluation.passed;
    final statusColor = passed ? AppColors.olive : scheme.error;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, pad.top + 16, 16, pad.bottom + 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EntranceAnimation(
            index: 0,
            child: GlassCard(
              thick: true,
              padding: const EdgeInsets.fromLTRB(20, 26, 20, 22),
              child: Column(
                children: [
                  CookieIcon(
                    icon: passed
                        ? Icons.workspace_premium_outlined
                        : Icons.replay_circle_filled_outlined,
                    color: passed ? AppColors.olive : AppColors.warningOrange,
                    size: 80,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    passed
                        ? 'Đạt Bài Kiểm Tra Chặng!'
                        : 'Chưa Đạt Bài Kiểm Tra',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    stageTitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (timedOut) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Hết thời gian làm bài · Hệ thống đã tự động nộp bài.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.warningOrange,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  GlassSurface(
                    borderRadius: BorderRadius.circular(100),
                    tint: statusColor.withValues(alpha: 0.18),
                    shadowScale: 0.4,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          passed
                              ? Icons.check_circle_rounded
                              : Icons.info_outline_rounded,
                          size: 18,
                          color: statusColor,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          passed
                              ? 'Đạt chuẩn ≥ 70% · +${evaluation.xpEarned} XP'
                              : 'Chưa đạt (cần ≥ 70%) · +${evaluation.xpEarned} XP',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: statusColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '${evaluation.scorePercent.toStringAsFixed(0)}%',
                    style: theme.textTheme.displaySmall?.copyWith(
                      color: statusColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${evaluation.correctCount}/${evaluation.totalQuestions} câu đúng · Thời gian ${_formatDuration(elapsedSeconds)}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    passed
                        ? 'Chúc mừng bạn đã hoàn thành kiểm tra cuối chặng $stageLevel và mở khóa chặng tiếp theo!'
                        : 'Bạn cần đạt tối thiểu 70% để mở khóa chặng tiếp theo. Hãy xem lại giải thích bên dưới và thử lại nhé.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (serverSynced) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Đã cập nhật tiến độ lên lộ trình học.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.olive,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          EntranceAnimation(
            index: 1,
            child: GlassCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Chi Tiết Theo Dạng Câu Hỏi',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  for (final type in QuizQuestionType.values)
                    if (evaluation.breakdownOf(type).totalCount > 0) ...[
                      _TypeBreakdownRow(
                        breakdown: evaluation.breakdownOf(type),
                      ),
                      const SizedBox(height: 10),
                    ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          EntranceAnimation(
            index: 2,
            child: GlassCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bảng Chi Tiết Đáp Án & Giải Thích',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  for (var i = 0; i < evaluation.questionResults.length; i++) ...[
                    if (i > 0) const Divider(height: 22),
                    _QuestionReviewItem(
                      index: i,
                      result: evaluation.questionResults[i],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          EntranceAnimation(
            index: 3,
            child: GlassButton(
              label: 'Quay lại lộ trình',
              icon: Icons.map_outlined,
              prominent: passed,
              expand: true,
              onPressed: onBackToRoadmap,
            ),
          ),
          const SizedBox(height: 10),
          EntranceAnimation(
            index: 4,
            child: GlassButton(
              label: 'Làm lại bài kiểm tra',
              icon: Icons.refresh_rounded,
              prominent: !passed,
              expand: true,
              onPressed: onRetake,
            ),
          ),
        ],
      ),
    );
  }
}

class _TypeBreakdownRow extends StatelessWidget {
  final StageQuizTypeBreakdown breakdown;

  const _TypeBreakdownRow({required this.breakdown});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ratio = breakdown.totalCount > 0
        ? breakdown.correctCount / breakdown.totalCount
        : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(breakdown.type.labelVi, style: theme.textTheme.bodyMedium),
            Text(
              '${breakdown.correctCount} / ${breakdown.totalCount}',
              style: theme.textTheme.titleSmall?.copyWith(color: AppColors.sky),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRSuperellipse(
          borderRadius: BorderRadius.circular(100),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 7,
            backgroundColor: scheme.outlineVariant.withValues(alpha: 0.35),
            valueColor: const AlwaysStoppedAnimation<Color>(AppColors.sky),
          ),
        ),
      ],
    );
  }
}

class _QuestionReviewItem extends StatelessWidget {
  final int index;
  final StageQuizQuestionResult result;

  const _QuestionReviewItem({
    required this.index,
    required this.result,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isCorrect = result.isCorrect;
    final statusColor = isCorrect ? AppColors.olive : scheme.error;
    final question = result.question;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Câu ${index + 1} · ${question.type.labelVi}',
              style: theme.textTheme.titleSmall,
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isCorrect ? Icons.check_circle_rounded : Icons.cancel_rounded,
                  size: 18,
                  color: statusColor,
                ),
                const SizedBox(width: 4),
                Text(
                  isCorrect ? 'Đúng' : 'Sai',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          question.promptVi,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        if (question.hanzi != null && question.hanzi!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            question.hanzi!,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 6),
        Text(
          'Bạn chọn: ${result.selectedOption ?? 'Chưa chọn'}',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: statusColor,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (!isCorrect) ...[
          const SizedBox(height: 2),
          Text(
            'Đáp án đúng: ${result.correctOption}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.olive,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        if (result.explanationVi.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            result.explanationVi,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _StageQuizErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _StageQuizErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: GlassCard(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CookieIcon(
                icon: CupertinoIcons.exclamationmark_triangle,
                color: AppColors.errorRed,
                size: 72,
              ),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              GlassButton(
                label: 'Thử lại',
                icon: Icons.refresh_rounded,
                prominent: true,
                onPressed: onRetry,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _formatDuration(int totalSeconds) {
  final clamped = math.max(0, totalSeconds);
  final minutes = clamped ~/ 60;
  final seconds = clamped % 60;
  return '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')}';
}
