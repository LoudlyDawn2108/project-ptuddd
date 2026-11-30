import '../../../core/contracts/models/quiz.dart';

/// Điểm tối thiểu (%) để vượt qua bài kiểm tra cuối chặng và mở chặng tiếp theo.
const double kStageQuizPassScore = 70.0;

/// XP thưởng khi đạt kiểm tra cuối chặng (`>= 70%`).
const int kStageQuizPassXp = 50;

/// XP khích lệ khi chưa đạt kiểm tra cuối chặng (`< 70%`).
const int kStageQuizFailXp = 10;

/// Kết quả chi tiết cho từng câu hỏi trong bài kiểm tra cuối chặng.
class StageQuizQuestionResult {
  final QuizQuestion question;
  final int? selectedIndex;
  final bool isCorrect;

  const StageQuizQuestionResult({
    required this.question,
    required this.selectedIndex,
    required this.isCorrect,
  });

  String? get selectedOption {
    final idx = selectedIndex;
    if (idx == null || idx < 0 || idx >= question.options.length) {
      return null;
    }
    return question.options[idx];
  }

  String get correctOption => question.options[question.correctIndex];

  String get explanationVi => question.explanationVi;
}

/// Thống kê kết quả theo từng dạng câu hỏi (`listen_choice`, `read_tf`, `hanzi_pinyin`, `fill_blank`).
class StageQuizTypeBreakdown {
  final QuizQuestionType type;
  final int correctCount;
  final int totalCount;

  const StageQuizTypeBreakdown({
    required this.type,
    required this.correctCount,
    required this.totalCount,
  });

  double get accuracyPercent => totalCount == 0
      ? 0.0
      : double.parse(((correctCount * 100.0) / totalCount).toStringAsFixed(1));
}

/// Kết quả chấm bài kiểm tra ngắn cuối chặng.
class StageQuizEvaluationResult {
  final int totalQuestions;
  final int answeredCount;
  final int correctCount;
  final double scorePercent;
  final bool passed;
  final int xpEarned;
  final Map<QuizQuestionType, StageQuizTypeBreakdown> breakdownByType;
  final List<StageQuizQuestionResult> questionResults;

  const StageQuizEvaluationResult({
    required this.totalQuestions,
    required this.answeredCount,
    required this.correctCount,
    required this.scorePercent,
    required this.passed,
    required this.xpEarned,
    required this.breakdownByType,
    required this.questionResults,
  });

  StageQuizTypeBreakdown breakdownOf(QuizQuestionType type) =>
      breakdownByType[type] ??
      StageQuizTypeBreakdown(type: type, correctCount: 0, totalCount: 0);

  Map<String, dynamic> toBreakdownJson() => {
    for (final entry in breakdownByType.entries)
      entry.key.wire: {
        'correct': entry.value.correctCount,
        'total': entry.value.totalCount,
      },
  };
}

/// Logic thuần Dart chấm điểm bài kiểm tra cuối chặng theo chuẩn HSK (`>= 70%`).
class StageQuizEvaluator {
  const StageQuizEvaluator._();

  static const double passScorePercent = kStageQuizPassScore;
  static const int passXp = kStageQuizPassXp;
  static const int failXp = kStageQuizFailXp;

  static StageQuizEvaluationResult evaluate(
    List<QuizQuestion> questions,
    Map<String, int> selectedAnswers,
  ) {
    final correctByType = {
      for (final type in QuizQuestionType.values) type: 0,
    };
    final totalByType = {
      for (final type in QuizQuestionType.values) type: 0,
    };
    final results = <StageQuizQuestionResult>[];
    var correctCount = 0;
    var answeredCount = 0;

    for (final question in questions) {
      final rawSelected = selectedAnswers[question.id];
      final selectedIndex =
          rawSelected != null &&
              rawSelected >= 0 &&
              rawSelected < question.options.length
          ? rawSelected
          : null;
      if (selectedIndex != null) {
        answeredCount++;
      }
      final isCorrect =
          selectedIndex != null && selectedIndex == question.correctIndex;

      totalByType[question.type] = (totalByType[question.type] ?? 0) + 1;
      if (isCorrect) {
        correctCount++;
        correctByType[question.type] = (correctByType[question.type] ?? 0) + 1;
      }

      results.add(
        StageQuizQuestionResult(
          question: question,
          selectedIndex: selectedIndex,
          isCorrect: isCorrect,
        ),
      );
    }

    final totalQuestions = questions.length;
    final scorePercent = totalQuestions == 0
        ? 0.0
        : double.parse(
            ((correctCount * 100.0) / totalQuestions).toStringAsFixed(1),
          );
    final passed = totalQuestions > 0 && scorePercent >= passScorePercent;
    final xpEarned = passed ? passXp : failXp;

    final breakdownByType = <QuizQuestionType, StageQuizTypeBreakdown>{
      for (final type in QuizQuestionType.values)
        type: StageQuizTypeBreakdown(
          type: type,
          correctCount: correctByType[type] ?? 0,
          totalCount: totalByType[type] ?? 0,
        ),
    };

    return StageQuizEvaluationResult(
      totalQuestions: totalQuestions,
      answeredCount: answeredCount,
      correctCount: correctCount,
      scorePercent: scorePercent,
      passed: passed,
      xpEarned: xpEarned,
      breakdownByType: Map<QuizQuestionType, StageQuizTypeBreakdown>.unmodifiable(
        breakdownByType,
      ),
      questionResults: List<StageQuizQuestionResult>.unmodifiable(results),
    );
  }
}
