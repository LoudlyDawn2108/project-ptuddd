import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/contracts/models/learning_event.dart';
import '../../../../core/contracts/models/lesson.dart';
import '../../../../core/contracts/models/path.dart';
import '../../../../core/contracts/progress_service.dart';
import '../../../../core/contracts/srs_service.dart';
import '../../../../core/widgets/glass.dart';
import '../lesson_providers.dart';

class LessonPracticeScreen extends ConsumerWidget {
  final int lessonId;

  const LessonPracticeScreen({super.key, required this.lessonId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lessonAsync = ref.watch(lessonDetailProvider(lessonId));
    final progressAsync = ref.watch(lessonProgressProvider);
    return GlassScaffold(
      appBar: const GlassAppBar(title: Text('Luyện Tập')),
      body: lessonAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _PracticeMessage(
          title: 'Không tải được bài luyện tập',
          message: '$error',
          action: GlassButton(
            label: 'Thử lại',
            icon: Icons.refresh_rounded,
            prominent: true,
            onPressed: () => ref.invalidate(lessonDetailProvider(lessonId)),
          ),
        ),
        data: (lesson) => lesson == null
            ? const _PracticeMessage(
                title: 'Không tìm thấy bài học',
                message: 'Bài học này không tồn tại hoặc đã bị gỡ.',
              )
            : progressAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => _PracticeMessage(
                  title: 'Không tải được tiến độ bài học',
                  message: '$error',
                  action: GlassButton(
                    label: 'Thử lại',
                    icon: Icons.refresh_rounded,
                    prominent: true,
                    onPressed: () => ref.invalidate(learningEventsProvider),
                  ),
                ),
                data: (progress) {
                  if (progress[lesson.code]?.unlocked != true) {
                    return _PracticeMessage(
                      title: 'Bài học đang bị khóa',
                      message:
                          'Hoàn thành bài học trước với ít nhất '
                          '${kPassScore.toInt()} điểm để mở khóa.',
                      action: GlassButton(
                        label: 'Quay lại danh sách bài học',
                        icon: Icons.arrow_back_rounded,
                        prominent: true,
                        onPressed: () => context.go(AppConstants.lessonsRoute),
                      ),
                    );
                  }
                  if (lesson.words.isEmpty) {
                    return const _PracticeMessage(
                      title: 'Bài học chưa có từ vựng',
                      message: 'Chưa thể tạo bài luyện tập cho nội dung này.',
                    );
                  }
                  return _LessonQuiz(lesson: lesson);
                },
              ),
      ),
    );
  }
}

class _LessonQuiz extends ConsumerStatefulWidget {
  final Lesson lesson;

  const _LessonQuiz({required this.lesson});

  @override
  ConsumerState<_LessonQuiz> createState() => _LessonQuizState();
}

class _LessonQuizState extends ConsumerState<_LessonQuiz> {
  late final List<Word> _questions = widget.lesson.words
      .take(min(5, widget.lesson.words.length))
      .toList();
  DateTime _startedAt = DateTime.now();
  late List<List<String>> _optionsByQuestion = _buildAllOptions();
  int _questionIndex = 0;
  int _correctAnswers = 0;
  String? _selectedAnswer;
  bool _saving = false;
  bool _completed = false;
  bool _srsAdded = false;
  String? _saveError;
  LearningEvent? _completionEvent;

  Word get _question => _questions[_questionIndex];

  List<String> get _options => _optionsByQuestion[_questionIndex];

  List<List<String>> _buildAllOptions() => [
    for (var index = 0; index < _questions.length; index++)
      _buildOptions(_questions[index], index),
  ];

  /// Làm lại từ đầu, đáp án được xáo lại; lượt mới ghi thành một sự kiện riêng.
  void _restart() => setState(() {
    _startedAt = DateTime.now();
    _optionsByQuestion = _buildAllOptions();
    _questionIndex = 0;
    _correctAnswers = 0;
    _selectedAnswer = null;
    _completed = false;
    _completionEvent = null;
  });

  List<String> _buildOptions(Word question, int questionIndex) {
    final alternatives = widget.lesson.words
        .where((word) => word.code != question.code)
        .map((word) => word.meaningVi)
        .where((meaning) => meaning != question.meaningVi)
        .toSet()
        .toList();
    final random = Random(
      _startedAt.microsecondsSinceEpoch ^
          _stableStringSeed(question.code) ^
          (questionIndex * 0x9e3779b9),
    );
    alternatives.shuffle(random);
    final options = <String>[question.meaningVi, ...alternatives.take(3)]
      ..shuffle(random);
    return options;
  }

  double get _score => _correctAnswers * 100 / _questions.length;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pad = MediaQuery.paddingOf(context);
    if (_completed) {
      return _PracticeResult(
        score: _score,
        nextLesson: _score >= kPassScore
            ? lessonAfter(
                ref.watch(lessonsProvider).value ?? const [],
                widget.lesson,
              )
            : null,
        onRetry: _restart,
        onChat: () => context.pushReplacement(
          Uri(
            path: AppConstants.aiChatRoute,
            queryParameters: {
              'lessonId': '${widget.lesson.id}',
              'title': widget.lesson.title,
            },
          ).toString(),
        ),
        onNextLesson: (lesson) => context.pushReplacement(
          '${AppConstants.lessonsRoute}/${lesson.id}',
        ),
        onReturn: () {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('${AppConstants.lessonsRoute}/${widget.lesson.id}');
          }
        },
      );
    }
    if (_optionsByQuestion.any((options) => options.length < 2)) {
      return _PracticeMessage(
        title: 'Chưa đủ đáp án để luyện tập',
        message: 'Bài học cần ít nhất hai nghĩa tiếng Việt khác nhau để tạo câu hỏi.',
        action: GlassButton(
          label: 'Quay lại bài học',
          icon: Icons.arrow_back_rounded,
          prominent: true,
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('${AppConstants.lessonsRoute}/${widget.lesson.id}');
            }
          },
        ),
      );
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(20, pad.top + 16, 20, pad.bottom + 28),
      children: [
        Text(
          widget.lesson.title,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: (_questionIndex + 1) / _questions.length,
        ),
        const SizedBox(height: 8),
        Text(
          'Câu ${_questionIndex + 1} / ${_questions.length}',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        GlassCard(
          thick: true,
          child: Column(
            children: [
              Text(_question.hanzi, style: theme.textTheme.displaySmall),
              const SizedBox(height: 6),
              Text(
                _question.pinyin,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              Text('Chọn nghĩa tiếng Việt', style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
        const SizedBox(height: 16),
        for (final option in _options) ...[
          GlassCard(
            onTap: _selectedAnswer == null ? () => _selectAnswer(option) : null,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(
              children: [
                Icon(
                  _selectedAnswer == option
                      ? (option == _question.meaningVi
                            ? Icons.check_circle_rounded
                            : Icons.cancel_rounded)
                      : Icons.circle_outlined,
                  color: _selectedAnswer == option
                      ? (option == _question.meaningVi
                            ? theme.colorScheme.primary
                            : theme.colorScheme.error)
                      : theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(option, style: theme.textTheme.bodyLarge)),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (_selectedAnswer != null) ...[
          Text(
            _selectedAnswer == _question.meaningVi
                ? 'Chính xác!'
                : 'Đáp án đúng: ${_question.meaningVi}',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              color: _selectedAnswer == _question.meaningVi
                  ? theme.colorScheme.primary
                  : theme.colorScheme.error,
            ),
          ),
          const SizedBox(height: 14),
          if (_saveError != null) ...[
            Text(
              'Không lưu được kết quả: $_saveError',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
            const SizedBox(height: 10),
          ],
          GlassButton(
            label: _saving
                ? 'Đang lưu kết quả…'
                : (_isLastQuestion ? 'Hoàn tất bài học' : 'Câu tiếp theo'),
            icon: _isLastQuestion
                ? Icons.check_rounded
                : Icons.arrow_forward_rounded,
            prominent: true,
            expand: true,
            onPressed: _saving
                ? null
                : (_isLastQuestion && _saveError != null ? _finish : _advance),
          ),
        ],
      ],
    );
  }

  bool get _isLastQuestion => _questionIndex == _questions.length - 1;

  void _selectAnswer(String answer) {
    setState(() {
      _selectedAnswer = answer;
      if (answer == _question.meaningVi) _correctAnswers++;
    });
  }

  Future<void> _advance() async {
    if (_selectedAnswer == null) return;
    if (_isLastQuestion) {
      await _finish();
      return;
    }
    setState(() {
      _questionIndex++;
      _selectedAnswer = null;
    });
  }

  Future<void> _finish() async {
    _completionEvent ??= _createCompletionEvent();
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      if (!_srsAdded) {
        await ref.read(srsServiceProvider).addWords(widget.lesson.words);
        _srsAdded = true;
      }
      await ref.read(progressServiceProvider).record(_completionEvent!);
      if (mounted) setState(() => _completed = true);
    } catch (error, stackTrace) {
      debugPrint('Không lưu được kết quả bài học: $error\n$stackTrace');
      if (mounted) setState(() => _saveError = '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  LearningEvent _createCompletionEvent() {
    final alreadyPassed = ref
        .read(progressServiceProvider)
        .events
        .any(
          (event) =>
              event.type == LearningEventType.lessonCompleted &&
              event.refId == widget.lesson.code &&
              (event.score ?? 0) >= kPassScore,
        );
    return LearningEvent(
      type: LearningEventType.lessonCompleted,
      xp: _score >= kPassScore && !alreadyPassed ? 20 : 0,
      durationSec: DateTime.now().difference(_startedAt).inSeconds,
      score: _score,
      refId: widget.lesson.code,
    );
  }
}

class _PracticeResult extends StatelessWidget {
  final double score;
  final Lesson? nextLesson;
  final VoidCallback onRetry;
  final VoidCallback onChat;
  final ValueChanged<Lesson> onNextLesson;
  final VoidCallback onReturn;

  const _PracticeResult({
    required this.score,
    required this.nextLesson,
    required this.onRetry,
    required this.onChat,
    required this.onNextLesson,
    required this.onReturn,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stars = starsForScore(score);
    final passed = score >= kPassScore;
    final next = nextLesson;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: GlassCard(
          thick: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                passed
                    ? Icons.celebration_outlined
                    : Icons.school_outlined,
                size: 56,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                passed ? 'Đã hoàn thành bài học' : 'Chưa đạt, thử lại nhé',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                '${score.toStringAsFixed(0)} điểm',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var index = 0; index < 3; index++)
                    Icon(
                      Icons.star_rounded,
                      color: index < stars
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                passed
                    ? 'Dùng ngay từ vừa học: trò chuyện với AI theo tình huống của bài.'
                    : 'Cần ít nhất ${kPassScore.toInt()} điểm để mở bài tiếp theo.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              if (passed)
                GlassButton(
                  label: 'Trò chuyện cùng AI',
                  icon: Icons.smart_toy_outlined,
                  prominent: true,
                  expand: true,
                  onPressed: onChat,
                )
              else
                GlassButton(
                  label: 'Làm lại',
                  icon: Icons.replay_rounded,
                  prominent: true,
                  expand: true,
                  onPressed: onRetry,
                ),
              if (next != null) ...[
                const SizedBox(height: 10),
                GlassButton(
                  label: 'Bài tiếp theo: ${next.title}',
                  icon: Icons.arrow_forward_rounded,
                  expand: true,
                  onPressed: () => onNextLesson(next),
                ),
              ],
              const SizedBox(height: 10),
              GlassButton(
                label: 'Quay lại bài học',
                icon: Icons.arrow_back_rounded,
                expand: true,
                onPressed: onReturn,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PracticeMessage extends StatelessWidget {
  final String title;
  final String message;
  final Widget? action;

  const _PracticeMessage({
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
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
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

int _stableStringSeed(String value) =>
    value.codeUnits.fold(0, (seed, unit) => (seed * 31 + unit) & 0x7fffffff);
