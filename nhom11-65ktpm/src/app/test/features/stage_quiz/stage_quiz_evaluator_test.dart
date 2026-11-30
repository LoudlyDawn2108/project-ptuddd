import 'dart:convert';
import 'dart:io';

import 'package:chailish/core/contracts/models/quiz.dart';
import 'package:chailish/features/stage_quiz/data/stage_quiz_repository.dart';
import 'package:chailish/features/stage_quiz/domain/stage_quiz_evaluator.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Dữ liệu đề kiểm tra cuối chặng (stage-hsk1.json & stage-hsk2.json)', () {
    for (final level in ['hsk1', 'hsk2']) {
      test(
        'stage-$level.json trùng giữa data/quizzes và assets/data/quizzes và đủ 4 dạng câu hỏi',
        () async {
          final sourceFile = File('../../data/quizzes/stage-$level.json');
          final assetFile = File('assets/data/quizzes/stage-$level.json');
          expect(sourceFile.existsSync(), isTrue);
          expect(assetFile.existsSync(), isTrue);
          expect(
            jsonDecode(assetFile.readAsStringSync()),
            jsonDecode(sourceFile.readAsStringSync()),
          );

          final raw = await rootBundle.loadString(
            StageQuizRepository.assetPathForLevel(level),
          );
          final questions = QuizQuestion.listFromJsonString(raw);
          expect(questions.length, inInclusiveRange(10, 12));
          expect(questions.map((q) => q.id).toSet(), hasLength(questions.length));
          expect(
            questions.map((q) => q.type).toSet(),
            containsAll(QuizQuestionType.values),
          );

          final expectedLevel =
              level == 'hsk1' ? QuizLevel.hsk1 : QuizLevel.hsk2;
          for (final q in questions) {
            expect(q.level, expectedLevel);
            expect(q.explanationVi.trim(), isNotEmpty);
            if (q.type == QuizQuestionType.listenChoice) {
              expect(q.hasAudio, isTrue, reason: '${q.id} thiếu ttsText');
            }
            if (q.type == QuizQuestionType.readTf) {
              expect(q.options, ['Đúng', 'Sai']);
            }
            if (q.type == QuizQuestionType.fillBlank) {
              expect(q.hanzi, contains('____'));
            }
          }
        },
      );
    }
  });

  group('StageQuizEvaluator', () {
    late List<QuizQuestion> hsk1Questions;

    setUp(() {
      final raw = File('assets/data/quizzes/stage-hsk1.json').readAsStringSync();
      hsk1Questions = QuizQuestion.listFromJsonString(raw);
    });

    test('đúng hết 12/12 đạt 100%, passed = true và thưởng 50 XP', () {
      final answers = {
        for (final q in hsk1Questions) q.id: q.correctIndex,
      };
      final result = StageQuizEvaluator.evaluate(hsk1Questions, answers);

      expect(result.totalQuestions, 12);
      expect(result.answeredCount, 12);
      expect(result.correctCount, 12);
      expect(result.scorePercent, 100.0);
      expect(result.passed, isTrue);
      expect(result.xpEarned, 50);

      for (final type in QuizQuestionType.values) {
        final bd = result.breakdownOf(type);
        expect(bd.totalCount, 3);
        expect(bd.correctCount, 3);
        expect(bd.accuracyPercent, 100.0);
      }
      expect(result.questionResults, hasLength(12));
      expect(
        result.questionResults.every((r) => r.isCorrect && r.explanationVi.isNotEmpty),
        isTrue,
      );
    });

    test('ngưỡng 70% mở chặng tiếp theo và XP 50 vs 10', () {
      final sampleTen = [
        for (var i = 0; i < 10; i++)
          QuizQuestion(
            id: 'q-$i',
            type: QuizQuestionType.hanziPinyin,
            level: QuizLevel.hsk1,
            promptVi: 'Câu $i',
            hanzi: '好',
            options: const ['hǎo', 'háo'],
            correctIndex: 0,
            explanationVi: 'Giải thích $i',
          ),
      ];

      // 7/10 = 70.0% -> Đạt (50 XP)
      final passBoundary = StageQuizEvaluator.evaluate(sampleTen, {
        for (var i = 0; i < 7; i++) 'q-$i': 0,
        for (var i = 7; i < 10; i++) 'q-$i': 1,
      });
      expect(passBoundary.scorePercent, 70.0);
      expect(passBoundary.passed, isTrue);
      expect(passBoundary.xpEarned, 50);

      // 6/10 = 60.0% -> Chưa đạt (10 XP)
      final failBoundary = StageQuizEvaluator.evaluate(sampleTen, {
        for (var i = 0; i < 6; i++) 'q-$i': 0,
        for (var i = 6; i < 10; i++) 'q-$i': 1,
      });
      expect(failBoundary.scorePercent, 60.0);
      expect(failBoundary.passed, isFalse);
      expect(failBoundary.xpEarned, 10);
    });

    test('8/12 (66.7%) chưa đạt chuẩn 70%, nhận 10 XP và breakdown chính xác', () {
      final answers = <String, int>{};
      final wrongTypes = <QuizQuestionType>{};
      for (final q in hsk1Questions) {
        if (wrongTypes.add(q.type)) {
          answers[q.id] = (q.correctIndex + 1) % q.options.length;
        } else {
          answers[q.id] = q.correctIndex;
        }
      }

      final result = StageQuizEvaluator.evaluate(hsk1Questions, answers);
      expect(result.correctCount, 8);
      expect(result.scorePercent, 66.7);
      expect(result.passed, isFalse);
      expect(result.xpEarned, 10);

      for (final type in QuizQuestionType.values) {
        final bd = result.breakdownOf(type);
        expect(bd.correctCount, 2);
        expect(bd.totalCount, 3);
      }
    });

    test('câu chưa trả lời tính là sai và giữ nguyên giải thích đáp án', () {
      final result = StageQuizEvaluator.evaluate(hsk1Questions, const {});
      expect(result.answeredCount, 0);
      expect(result.correctCount, 0);
      expect(result.scorePercent, 0.0);
      expect(result.passed, isFalse);
      expect(result.xpEarned, 10);
      for (final item in result.questionResults) {
        expect(item.selectedIndex, isNull);
        expect(item.selectedOption, isNull);
        expect(item.isCorrect, isFalse);
        expect(item.correctOption, isNotEmpty);
        expect(item.explanationVi, isNotEmpty);
      }
    });
  });
}
