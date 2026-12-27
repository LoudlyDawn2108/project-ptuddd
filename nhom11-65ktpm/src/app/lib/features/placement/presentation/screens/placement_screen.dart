import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/contracts/contracts.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/glass.dart';
import '../../data/placement_repository.dart';
import '../../domain/placement_evaluator.dart';
import '../placement_providers.dart';

class PlacementTestScreen extends ConsumerWidget {
  const PlacementTestScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final questionsAsync = ref.watch(placementQuestionsProvider);
    return GlassScaffold(
      appBar: const GlassAppBar(title: Text('Kiểm Tra Đầu Vào')),
      body: questionsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorState(
          message: 'Không tải được bộ câu hỏi kiểm tra.\n$error',
          onRetry: () => ref.invalidate(placementQuestionsProvider),
        ),
        data: (questions) {
          if (questions.isEmpty) {
            return _ErrorState(
              message: 'Chưa có câu hỏi kiểm tra đầu vào.',
              onRetry: () => ref.invalidate(placementQuestionsProvider),
            );
          }
          return _PlacementQuizBody(questions: questions);
        },
      ),
    );
  }
}

class _PlacementQuizBody extends ConsumerStatefulWidget {
  final List<QuizQuestion> questions;

  const _PlacementQuizBody({required this.questions});

  @override
  ConsumerState<_PlacementQuizBody> createState() => _PlacementQuizBodyState();
}

class _PlacementQuizBodyState extends ConsumerState<_PlacementQuizBody> {
  late DateTime _startedAt = DateTime.now();
  int _currentIndex = 0;
  final Map<String, int> _answers = {};
  bool _submitting = false;
  PlacementEvaluationResult? _evaluation;
  PlacementSubmitResponse? _serverResult;

  QuizQuestion get _question => widget.questions[_currentIndex];
  int? get _selectedIndex => _answers[_question.id];
  bool get _isLastQuestion => _currentIndex == widget.questions.length - 1;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final evaluation = _evaluation;
    if (evaluation != null) {
      return _PlacementSummaryView(
        evaluation: evaluation,
        serverResult: _serverResult,
        pad: pad,
        // Giữ Trang chủ bên dưới để từ Lộ trình còn quay lại được (go() sẽ xoá hết màn trước).
        onStartLearning: () => context.pushReplacement(AppConstants.roadmapRoute),
        onRetake: _restart,
      );
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final question = _question;
    final selected = _selectedIndex;
    final answered = selected != null;
    final isCorrect = answered && selected == question.correctIndex;
    final progress = (_currentIndex + 1) / widget.questions.length;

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
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              tint: AppColors.sky.withValues(alpha: 0.16),
              shadowScale: 0.4,
              child: Text(
                question.level.labelVi,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: AppColors.sky,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              'Câu ${_currentIndex + 1} / ${widget.questions.length}',
              style: theme.textTheme.titleSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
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
        const SizedBox(height: 18),
        GlassCard(
          thick: true,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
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
              const SizedBox(height: 10),
              Text(
                question.promptVi,
                style: theme.textTheme.titleMedium,
              ),
              if (question.hasAudio) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Pressable(
                        onTap: () => _speak(question.ttsText!, slow: false),
                        semanticLabel: 'Nghe phát âm',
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
        for (var i = 0; i < question.options.length; i++) ...[
          _QuizOptionTile(
            key: ValueKey('placement-option-$i'),
            label: question.options[i],
            index: i,
            isSelected: selected == i,
            isCorrectOption: i == question.correctIndex,
            revealResult: answered,
            onTap: answered ? null : () => _selectOption(i),
          ),
          const SizedBox(height: 10),
        ],
        if (answered) ...[
          const SizedBox(height: 4),
          GlassSurface(
            borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
            padding: const EdgeInsets.all(14),
            tint: (isCorrect ? AppColors.olive : scheme.error).withValues(
              alpha: 0.14,
            ),
            shadowScale: 0.4,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  isCorrect
                      ? Icons.check_circle_rounded
                      : Icons.info_outline_rounded,
                  color: isCorrect ? AppColors.olive : scheme.error,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isCorrect ? 'Chính xác!' : 'Chưa chính xác',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: isCorrect ? AppColors.olive : scheme.error,
                        ),
                      ),
                      if (question.explanationVi.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          question.explanationVi,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurface,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GlassButton(
            label: _submitting
                ? 'Đang lưu kết quả…'
                : (_isLastQuestion ? 'Xem kết quả' : 'Câu tiếp theo'),
            icon: _isLastQuestion
                ? Icons.check_rounded
                : Icons.arrow_forward_rounded,
            prominent: true,
            expand: true,
            onPressed: _submitting ? null : _advance,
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

  Future<void> _advance() async {
    await ref.read(ttsServiceProvider).stop();
    if (!_isLastQuestion) {
      setState(() {
        _currentIndex++;
      });
      return;
    }
    await _finish();
  }

  Future<void> _finish() async {
    setState(() {
      _submitting = true;
    });
    final evaluation = PlacementEvaluator.evaluate(widget.questions, _answers);
    final durationSec = DateTime.now().difference(_startedAt).inSeconds;
    final eventId = newUuid();

    try {
      await ref.read(progressServiceProvider).record(
        LearningEvent(
          id: eventId,
          type: LearningEventType.placementCompleted,
          xp: 0,
          durationSec: durationSec,
          score: evaluation.scorePercent,
          data: {
            'level': evaluation.assignedLevel,
            'breakdown': evaluation.toBreakdownJson(),
          },
        ),
      );
    } catch (e) {
      debugPrint('Không ghi được sự kiện placement_completed: $e');
    }

    PlacementSubmitResponse? serverResult;
    try {
      serverResult = await ref
          .read(placementRepositoryProvider)
          .submitResult(
            answers: Map<String, int>.unmodifiable(_answers),
            evaluation: evaluation,
            durationSec: durationSec,
            eventId: eventId,
          );
    } catch (e) {
      debugPrint('Không đồng bộ được kết quả kiểm tra đầu vào: $e');
    }

    if (serverResult != null) {
      ref.invalidate(currentUserProvider);
      ref.invalidate(pathRepositoryProvider);
    }

    if (!mounted) return;
    setState(() {
      _submitting = false;
      _evaluation = evaluation;
      _serverResult = serverResult;
    });
  }

  void _restart() {
    ref.read(ttsServiceProvider).stop();
    setState(() {
      _startedAt = DateTime.now();
      _currentIndex = 0;
      _answers.clear();
      _submitting = false;
      _evaluation = null;
      _serverResult = null;
    });
  }
}

class _QuizOptionTile extends StatelessWidget {
  final String label;
  final int index;
  final bool isSelected;
  final bool isCorrectOption;
  final bool revealResult;
  final VoidCallback? onTap;

  const _QuizOptionTile({
    super.key,
    required this.label,
    required this.index,
    required this.isSelected,
    required this.isCorrectOption,
    required this.revealResult,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    Color? tint;
    IconData leadingIcon = Icons.circle_outlined;
    Color iconColor = scheme.onSurfaceVariant;

    if (revealResult) {
      if (isCorrectOption) {
        tint = AppColors.olive.withValues(alpha: 0.18);
        leadingIcon = Icons.check_circle_rounded;
        iconColor = AppColors.olive;
      } else if (isSelected) {
        tint = scheme.error.withValues(alpha: 0.16);
        leadingIcon = Icons.cancel_rounded;
        iconColor = scheme.error;
      }
    } else if (isSelected) {
      tint = scheme.primary.withValues(alpha: 0.16);
      leadingIcon = Icons.radio_button_checked_rounded;
      iconColor = scheme.primary;
    }

    final prefix = String.fromCharCode(65 + index);

    return Pressable(
      onTap: onTap,
      pressedScale: 0.97,
      semanticLabel: '$prefix. $label',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: GlassSurface(
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
          tint: tint,
          shadowScale: 0.6,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(leadingIcon, color: iconColor, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: isSelected || (revealResult && isCorrectOption)
                        ? FontWeight.w600
                        : FontWeight.w400,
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

class _PlacementSummaryView extends StatelessWidget {
  final PlacementEvaluationResult evaluation;
  final PlacementSubmitResponse? serverResult;
  final EdgeInsets pad;
  final VoidCallback onStartLearning;
  final VoidCallback onRetake;

  const _PlacementSummaryView({
    required this.evaluation,
    required this.serverResult,
    required this.pad,
    required this.onStartLearning,
    required this.onRetake,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final assignedLevel = serverResult?.assignedLevel ?? evaluation.assignedLevel;
    final startingStage =
        serverResult?.startingStageTitle ?? evaluation.startingStageTitle;
    final startingLesson =
        serverResult?.startingNodeTitle ?? evaluation.startingLessonTitle;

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
                const CookieIcon(
                  icon: Icons.workspace_premium_outlined,
                  color: AppColors.sky,
                  size: 80,
                ),
                const SizedBox(height: 16),
                Text(
                  'Kết Quả Kiểm Tra Đầu Vào',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 10),
                GlassSurface(
                  borderRadius: BorderRadius.circular(100),
                  tint: AppColors.sky.withValues(alpha: 0.2),
                  shadowScale: 0.4,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Text(
                    'Trình độ: $assignedLevel · ${evaluation.levelTitleVi}',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: AppColors.sky,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '${evaluation.correctCount}/${evaluation.totalQuestions} câu đúng '
                  '(${evaluation.scorePercent.toStringAsFixed(0)}%)',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  evaluation.recommendationVi,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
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
                Text('Chi Tiết Theo Cấp Độ', style: theme.textTheme.titleMedium),
                const SizedBox(height: 12),
                _BreakdownRow(
                  label: 'Ngữ âm Pinyin',
                  correct: evaluation.pinyinCorrect,
                  total: evaluation.pinyinTotal,
                ),
                const SizedBox(height: 10),
                _BreakdownRow(
                  label: 'HSK 1',
                  correct: evaluation.hsk1Correct,
                  total: evaluation.hsk1Total,
                ),
                const SizedBox(height: 10),
                _BreakdownRow(
                  label: 'HSK 2',
                  correct: evaluation.hsk2Correct,
                  total: evaluation.hsk2Total,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        EntranceAnimation(
          index: 2,
          child: GlassCard(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                const CookieIcon(
                  icon: CupertinoIcons.map,
                  color: AppColors.sky,
                  size: 48,
                  lobes: 6,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Điểm Bắt Đầu Đề Xuất',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$startingStage · $startingLesson',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      if (serverResult != null &&
                          serverResult!.unlockedCount > 0) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Đã mở khóa ${serverResult!.unlockedCount} chặng/bài trên lộ trình.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.olive,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        EntranceAnimation(
          index: 3,
          child: GlassButton(
            label: 'Bắt đầu học ngay',
            icon: Icons.play_arrow_rounded,
            prominent: true,
            expand: true,
            onPressed: onStartLearning,
          ),
        ),
        const SizedBox(height: 10),
        EntranceAnimation(
          index: 4,
          child: GlassButton(
            label: 'Làm lại bài kiểm tra',
            icon: Icons.refresh_rounded,
            expand: true,
            onPressed: onRetake,
          ),
        ),
        ],
      ),
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  final String label;
  final int correct;
  final int total;

  const _BreakdownRow({
    required this.label,
    required this.correct,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ratio = total > 0 ? correct / total : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: theme.textTheme.bodyMedium),
            Text(
              '$correct / $total',
              style: theme.textTheme.titleSmall?.copyWith(
                color: AppColors.sky,
              ),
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

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorState({required this.message, required this.onRetry});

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
