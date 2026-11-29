import '../../../core/contracts/models/quiz.dart';

/// Kết quả chấm bài kiểm tra đầu vào theo 3 bậc: `beginner`, `HSK1`, `HSK2`.
class PlacementEvaluationResult {
  final int totalQuestions;
  final int correctCount;
  final double scorePercent;
  final int pinyinCorrect;
  final int pinyinTotal;
  final int hsk1Correct;
  final int hsk1Total;
  final int hsk2Correct;
  final int hsk2Total;
  final String assignedLevel;
  final String levelTitleVi;
  final String startingStageTitle;
  final String startingLessonTitle;
  final String recommendationVi;

  const PlacementEvaluationResult({
    required this.totalQuestions,
    required this.correctCount,
    required this.scorePercent,
    required this.pinyinCorrect,
    required this.pinyinTotal,
    required this.hsk1Correct,
    required this.hsk1Total,
    required this.hsk2Correct,
    required this.hsk2Total,
    required this.assignedLevel,
    required this.levelTitleVi,
    required this.startingStageTitle,
    required this.startingLessonTitle,
    required this.recommendationVi,
  });

  Map<String, int> toBreakdownJson() => {
    'pinyin_correct': pinyinCorrect,
    'pinyin_total': pinyinTotal,
    'hsk1_correct': hsk1Correct,
    'hsk1_total': hsk1Total,
    'hsk2_correct': hsk2Correct,
    'hsk2_total': hsk2Total,
  };
}

/// Logic thuần chấm điểm kiểm tra đầu vào và đề xuất điểm bắt đầu trên lộ trình.
class PlacementEvaluator {
  const PlacementEvaluator._();

  static PlacementEvaluationResult evaluate(
    List<QuizQuestion> questions,
    Map<String, int> selectedAnswers,
  ) {
    var pinyinCorrect = 0;
    var pinyinTotal = 0;
    var hsk1Correct = 0;
    var hsk1Total = 0;
    var hsk2Correct = 0;
    var hsk2Total = 0;

    for (final q in questions) {
      final chosen = selectedAnswers[q.id];
      final isCorrect = chosen != null && chosen == q.correctIndex;
      switch (q.level) {
        case QuizLevel.pinyin:
          pinyinTotal++;
          if (isCorrect) pinyinCorrect++;
          break;
        case QuizLevel.hsk1:
          hsk1Total++;
          if (isCorrect) hsk1Correct++;
          break;
        case QuizLevel.hsk2:
          hsk2Total++;
          if (isCorrect) hsk2Correct++;
          break;
      }
    }

    final totalQuestions = questions.length;
    final correctCount = pinyinCorrect + hsk1Correct + hsk2Correct;
    final scorePercent = totalQuestions == 0
        ? 0.0
        : double.parse(
            ((correctCount * 100.0) / totalQuestions).toStringAsFixed(1),
          );

    final pinyinRatio = pinyinTotal > 0 ? pinyinCorrect / pinyinTotal : 0.0;
    final hsk1Ratio = hsk1Total > 0 ? hsk1Correct / hsk1Total : 0.0;
    final hsk2Ratio = hsk2Total > 0 ? hsk2Correct / hsk2Total : 0.0;

    final String assignedLevel;
    if (totalQuestions > 0 &&
        scorePercent >= 73.0 &&
        hsk1Ratio >= 0.6 &&
        hsk2Ratio >= 0.6) {
      assignedLevel = 'HSK2';
    } else if (totalQuestions > 0 &&
        scorePercent >= 40.0 &&
        (pinyinRatio >= 0.6 || hsk1Ratio >= 0.6)) {
      assignedLevel = 'HSK1';
    } else {
      assignedLevel = 'beginner';
    }

    final (
      levelTitleVi,
      startingStageTitle,
      startingLessonTitle,
      recommendationVi,
    ) = switch (assignedLevel) {
      'HSK2' => (
        'Sơ trung cấp · HSK 2',
        'Chặng 2 · HSK 2',
        'Bài 1: Gia đình và người thân',
        'Bạn đã nắm vững nền tảng Pinyin và HSK 1. Hệ thống đã mở khóa toàn bộ chặng HSK 1 để bạn bắt đầu ngay từ HSK 2.',
      ),
      'HSK1' => (
        'Sơ cấp · HSK 1',
        'Chặng 1 · HSK 1',
        'Bài 4: Thời gian trong ngày',
        'Bạn đã quen với Pinyin và các mẫu câu chào hỏi cơ bản. Hệ thống đã mở khóa 3 bài đầu HSK 1 để bạn tiếp tục từ Bài 4.',
      ),
      _ => (
        'Người mới bắt đầu',
        'Chặng 1 · HSK 1',
        'Bài 1: Chào hỏi cơ bản',
        'Bạn sẽ bắt đầu từ những bài nền tảng đầu tiên để làm quen thanh điệu, Pinyin và giao tiếp cơ bản.',
      ),
    };

    return PlacementEvaluationResult(
      totalQuestions: totalQuestions,
      correctCount: correctCount,
      scorePercent: scorePercent,
      pinyinCorrect: pinyinCorrect,
      pinyinTotal: pinyinTotal,
      hsk1Correct: hsk1Correct,
      hsk1Total: hsk1Total,
      hsk2Correct: hsk2Correct,
      hsk2Total: hsk2Total,
      assignedLevel: assignedLevel,
      levelTitleVi: levelTitleVi,
      startingStageTitle: startingStageTitle,
      startingLessonTitle: startingLessonTitle,
      recommendationVi: recommendationVi,
    );
  }
}
