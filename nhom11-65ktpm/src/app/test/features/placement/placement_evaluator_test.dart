import 'dart:convert';
import 'dart:io';

import 'package:chailish/core/contracts/models/quiz.dart';
import 'package:chailish/core/network/api_client.dart';
import 'package:chailish/core/storage/secure_storage_service.dart';
import 'package:chailish/features/placement/data/placement_repository.dart';
import 'package:chailish/features/placement/domain/placement_evaluator.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Dữ liệu placement.json & schema chung', () {
    test('asset placement.json trùng với data/quizzes/placement.json và hợp lệ', () async {
      final sourceFile = File('../../data/quizzes/placement.json');
      final assetFile = File('assets/data/quizzes/placement.json');
      expect(sourceFile.existsSync(), isTrue);
      expect(assetFile.existsSync(), isTrue);
      expect(
        jsonDecode(assetFile.readAsStringSync()),
        jsonDecode(sourceFile.readAsStringSync()),
      );

      final raw = await rootBundle.loadString(PlacementRepository.assetPath);
      final questions = QuizQuestion.listFromJsonString(raw);
      expect(questions, hasLength(15));
      expect(questions.map((q) => q.id).toSet(), hasLength(15));
      expect(questions.where((q) => q.level == QuizLevel.pinyin), hasLength(5));
      expect(questions.where((q) => q.level == QuizLevel.hsk1), hasLength(5));
      expect(questions.where((q) => q.level == QuizLevel.hsk2), hasLength(5));
      expect(
        questions.map((q) => q.type).toSet(),
        containsAll(QuizQuestionType.values),
      );
      for (final q in questions) {
        expect(q.explanationVi.trim(), isNotEmpty);
        if (q.type == QuizQuestionType.listenChoice) {
          expect(q.hasAudio, isTrue, reason: '${q.id} thiếu ttsText');
        }
      }
    });
  });

  group('PlacementEvaluator', () {
    late List<QuizQuestion> questions;

    setUp(() {
      final raw = File('assets/data/quizzes/placement.json').readAsStringSync();
      questions = QuizQuestion.listFromJsonString(raw);
    });

    Map<String, int> buildAnswers({
      required int pinyinCorrect,
      required int hsk1Correct,
      required int hsk2Correct,
    }) {
      final counts = {
        QuizLevel.pinyin: 0,
        QuizLevel.hsk1: 0,
        QuizLevel.hsk2: 0,
      };
      final targets = {
        QuizLevel.pinyin: pinyinCorrect,
        QuizLevel.hsk1: hsk1Correct,
        QuizLevel.hsk2: hsk2Correct,
      };
      final answers = <String, int>{};
      for (final q in questions) {
        final cur = counts[q.level]!;
        final target = targets[q.level]!;
        if (cur < target) {
          answers[q.id] = q.correctIndex;
        } else {
          answers[q.id] = (q.correctIndex + 1) % q.options.length;
        }
        counts[q.level] = cur + 1;
      }
      return answers;
    }

    test('0/15 trả về beginner và gợi ý Bài 1 HSK 1', () {
      final res = PlacementEvaluator.evaluate(
        questions,
        buildAnswers(pinyinCorrect: 0, hsk1Correct: 0, hsk2Correct: 0),
      );
      expect(res.assignedLevel, 'beginner');
      expect(res.correctCount, 0);
      expect(res.scorePercent, 0.0);
      expect(res.startingLessonTitle, contains('Bài 1'));
    });

    test('chỉ đúng 5/5 Pinyin (33.3%) vẫn xếp beginner', () {
      final res = PlacementEvaluator.evaluate(
        questions,
        buildAnswers(pinyinCorrect: 5, hsk1Correct: 0, hsk2Correct: 0),
      );
      expect(res.assignedLevel, 'beginner');
      expect(res.pinyinCorrect, 5);
    });

    test('đạt Pinyin + HSK1 cơ bản xếp HSK1 và gợi ý Bài 4', () {
      final res = PlacementEvaluator.evaluate(
        questions,
        buildAnswers(pinyinCorrect: 4, hsk1Correct: 3, hsk2Correct: 1),
      );
      expect(res.assignedLevel, 'HSK1');
      expect(res.correctCount, 8);
      expect(res.startingLessonTitle, contains('Bài 4'));
    });

    test('11/15 nhưng HSK2 chỉ đúng 1/5 giữ ở HSK1', () {
      final res = PlacementEvaluator.evaluate(
        questions,
        buildAnswers(pinyinCorrect: 5, hsk1Correct: 5, hsk2Correct: 1),
      );
      expect(res.assignedLevel, 'HSK1');
    });

    test('đạt >= 11/15 và >= 3/5 ở HSK1 & HSK2 xếp HSK2', () {
      final res = PlacementEvaluator.evaluate(
        questions,
        buildAnswers(pinyinCorrect: 4, hsk1Correct: 4, hsk2Correct: 4),
      );
      expect(res.assignedLevel, 'HSK2');
      expect(res.scorePercent, 80.0);
      expect(res.startingStageTitle, contains('HSK 2'));
    });

    test('15/15 xếp HSK2 với 100%', () {
      final res = PlacementEvaluator.evaluate(
        questions,
        buildAnswers(pinyinCorrect: 5, hsk1Correct: 5, hsk2Correct: 5),
      );
      expect(res.assignedLevel, 'HSK2');
      expect(res.scorePercent, 100.0);
    });
  });

  group('PlacementRepository', () {
    late SecureStorageService storage;

    setUp(() {
      FlutterSecureStorage.setMockInitialValues({});
      storage = SecureStorageService(const FlutterSecureStorage());
    });

    test('trả null khi chưa đăng nhập mà không ném lỗi', () async {
      final api = ApiClient(
        baseUrl: 'http://x/api',
        storage: storage,
        client: MockClient((_) async => throw StateError('must not call')),
      );
      final repo = PlacementRepository(api, storage);
      final questions = await repo.loadQuestions();
      final eval = PlacementEvaluator.evaluate(questions, {});

      final res = await repo.submitResult(
        answers: {},
        evaluation: eval,
        durationSec: 30,
        eventId: '00000000-0000-4000-8000-000000000001',
      );
      expect(res, isNull);
    });

    test('gửi POST /api/placement-test khi đã đăng nhập', () async {
      await storage.saveToken('jwt-token');
      late http.Request captured;
      final api = ApiClient(
        baseUrl: 'http://x/api',
        storage: storage,
        client: MockClient((req) async {
          captured = req;
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'assigned_level': 'HSK1',
                'score': 60.0,
                'unlocked_count': 4,
                'placement_done': true,
                'starting_node': {
                  'id': 4,
                  'title': 'Thời gian trong ngày',
                  'order_index': 4,
                  'node_type': 'lesson',
                  'lesson_id': 4,
                  'stage_id': 1,
                  'stage_code': 'hsk1-stage-1',
                  'stage_title': 'HSK 1 - Khởi động',
                  'stage_level': 'HSK1',
                },
              }),
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      final repo = PlacementRepository(api, storage);
      final questions = await repo.loadQuestions();
      final eval = PlacementEvaluator.evaluate(questions, {
        for (final q in questions.take(9)) q.id: q.correctIndex,
      });

      final res = await repo.submitResult(
        answers: {for (final q in questions.take(9)) q.id: q.correctIndex},
        evaluation: eval,
        durationSec: 65,
        eventId: '00000000-0000-4000-8000-000000000002',
      );
      expect(captured.url.path, '/api/placement-test');
      expect(captured.headers['Authorization'], 'Bearer jwt-token');
      expect(res, isNotNull);
      expect(res!.assignedLevel, 'HSK1');
      expect(res.unlockedCount, 4);
      expect(res.startingNodeTitle, 'Thời gian trong ngày');
    });
  });
}
