import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../core/config/app_config.dart';
import '../../../core/contracts/lesson_repository.dart';
import '../../../core/contracts/models/lesson.dart';
import '../../../core/contracts/models/quiz.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/secure_storage_service.dart';

/// Đọc đề kiểm tra cuối chặng từ `assets/data/quizzes/stage-<level>.json`,
/// sinh bộ câu hỏi dự phòng từ [LessonRepository] nếu thiếu file chặng,
/// và gửi kết quả hoàn thành node lên server khi đã đăng nhập.
class StageQuizRepository {
  final ApiClient _api;
  final SecureStorageService _storage;
  final LessonRepository _lessons;
  final AssetBundle _bundle;

  StageQuizRepository(
    this._api,
    this._storage,
    this._lessons, {
    AssetBundle? bundle,
  }) : _bundle = bundle ?? rootBundle;

  static String normalizeLevel(String stageLevel) {
    final cleaned = stageLevel.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    return cleaned.isEmpty ? 'HSK1' : cleaned;
  }

  static String assetPathForLevel(String stageLevel) {
    final slug = normalizeLevel(stageLevel).toLowerCase();
    return 'assets/data/quizzes/stage-$slug.json';
  }

  Future<List<QuizQuestion>> loadQuestions(String stageLevel) async {
    final path = assetPathForLevel(stageLevel);
    try {
      final raw = await _bundle.loadString(path);
      if (raw.trim().isNotEmpty) {
        final questions = QuizQuestion.listFromJsonString(raw);
        if (questions.isNotEmpty) return questions;
      }
    } catch (error) {
      debugPrint(
        'StageQuizRepository: không đọc được $path ($error), sinh đề dự phòng từ bài học.',
      );
    }
    return generateFallbackQuestions(stageLevel);
  }

  Future<List<QuizQuestion>> generateFallbackQuestions(
    String stageLevel, {
    int limit = 12,
  }) async {
    final normalized = normalizeLevel(stageLevel);
    final allLessons = await _lessons.lessons();
    final levelLessons = allLessons
        .where((lesson) => normalizeLevel(lesson.level) == normalized)
        .toList(growable: false);
    final sourceLessons = levelLessons.isNotEmpty ? levelLessons : allLessons;

    final seenHanzi = <String>{};
    final words = <Word>[
      for (final lesson in sourceLessons)
        for (final word in lesson.words)
          if (word.hanzi.trim().isNotEmpty && seenHanzi.add(word.hanzi)) word,
    ];

    if (words.length < 2) return const [];

    final quizLevel = switch (normalized) {
      'HSK2' => QuizLevel.hsk2,
      'PINYIN' => QuizLevel.pinyin,
      _ => QuizLevel.hsk1,
    };

    final exampleWords = [
      for (final word in words)
        if (word.example != null &&
            word.example!.hanzi.contains(word.hanzi))
          word,
    ];

    final questions = <QuizQuestion>[];
    var wordCursor = 0;
    var exampleCursor = 0;
    var tfCount = 0;
    const types = QuizQuestionType.values;

    while (questions.length < limit && wordCursor < words.length * 3) {
      final type = types[questions.length % types.length];
      final word = words[wordCursor % words.length];
      wordCursor++;

      final qIndex = questions.length;
      final id = 'fallback-${normalized.toLowerCase()}-${qIndex + 1}';

      switch (type) {
        case QuizQuestionType.listenChoice:
          final distractors = _pickDistinctValues(
            words,
            exclude: word.meaningVi,
            selector: (w) => w.meaningVi,
          );
          if (distractors.isEmpty) continue;
          final options = _insertAtSlot(
            word.meaningVi,
            distractors,
            qIndex,
          );
          questions.add(
            QuizQuestion(
              id: id,
              type: QuizQuestionType.listenChoice,
              level: quizLevel,
              promptVi: 'Nghe và chọn nghĩa tiếng Việt đúng:',
              ttsText: word.hanzi,
              options: options.options,
              correctIndex: options.correctIndex,
              explanationVi:
                  '${word.hanzi} (${word.pinyin}) có nghĩa là "${word.meaningVi}".',
            ),
          );
          break;

        case QuizQuestionType.hanziPinyin:
          final distractors = _pickDistinctValues(
            words,
            exclude: word.pinyin,
            selector: (w) => w.pinyin,
          );
          if (distractors.isEmpty) continue;
          final options = _insertAtSlot(word.pinyin, distractors, qIndex);
          questions.add(
            QuizQuestion(
              id: id,
              type: QuizQuestionType.hanziPinyin,
              level: quizLevel,
              promptVi: 'Chọn phiên âm Pinyin đúng cho từ sau:',
              hanzi: word.hanzi,
              options: options.options,
              correctIndex: options.correctIndex,
              explanationVi:
                  '${word.hanzi} đọc là ${word.pinyin} (${word.meaningVi}).',
            ),
          );
          break;

        case QuizQuestionType.readTf:
          final falseMeanings = _pickDistinctValues(
            words,
            exclude: word.meaningVi,
            selector: (w) => w.meaningVi,
            maxCount: 1,
          );
          final isTrue = tfCount.isEven || falseMeanings.isEmpty;
          tfCount++;
          final shownMeaning = isTrue ? word.meaningVi : falseMeanings.first;
          questions.add(
            QuizQuestion(
              id: id,
              type: QuizQuestionType.readTf,
              level: quizLevel,
              promptVi:
                  'Từ sau có nghĩa là "$shownMeaning" — Đúng hay Sai?',
              hanzi: word.hanzi,
              pinyin: word.pinyin,
              options: const ['Đúng', 'Sai'],
              correctIndex: isTrue ? 0 : 1,
              explanationVi: isTrue
                  ? 'Đúng. ${word.hanzi} (${word.pinyin}) nghĩa là "${word.meaningVi}".'
                  : 'Sai. ${word.hanzi} (${word.pinyin}) nghĩa là "${word.meaningVi}", không phải "$shownMeaning".',
            ),
          );
          break;

        case QuizQuestionType.fillBlank:
          if (exampleWords.isEmpty) {
            final distractors = _pickDistinctValues(
              words,
              exclude: word.hanzi,
              selector: (w) => w.hanzi,
            );
            if (distractors.isEmpty) continue;
            final options = _insertAtSlot(word.hanzi, distractors, qIndex);
            questions.add(
              QuizQuestion(
                id: id,
                type: QuizQuestionType.fillBlank,
                level: quizLevel,
                promptVi:
                    'Chọn chữ Hán phù hợp với nghĩa "${word.meaningVi}":',
                hanzi: '____ (${word.pinyin})',
                options: options.options,
                correctIndex: options.correctIndex,
                explanationVi:
                    '${word.hanzi} (${word.pinyin}) có nghĩa là "${word.meaningVi}".',
              ),
            );
            break;
          }
          final target = exampleWords[exampleCursor % exampleWords.length];
          exampleCursor++;
          final example = target.example!;
          final blankSentence = example.hanzi.replaceFirst(
            target.hanzi,
            '____',
          );
          final distractors = _pickDistinctValues(
            words,
            exclude: target.hanzi,
            selector: (w) => w.hanzi,
          );
          if (distractors.isEmpty) continue;
          final options = _insertAtSlot(target.hanzi, distractors, qIndex);
          questions.add(
            QuizQuestion(
              id: id,
              type: QuizQuestionType.fillBlank,
              level: quizLevel,
              promptVi: 'Chọn từ thích hợp điền vào chỗ trống:',
              hanzi: blankSentence,
              pinyin: example.pinyin.isNotEmpty
                  ? example.pinyin.replaceFirst(
                      RegExp(
                        RegExp.escape(target.pinyin),
                        caseSensitive: false,
                      ),
                      '____',
                    )
                  : null,
              options: options.options,
              correctIndex: options.correctIndex,
              explanationVi:
                  'Câu đúng: ${example.hanzi} (${example.meaningVi}).',
            ),
          );
          break;
      }
    }

    return questions;
  }

  /// Thử gửi `POST /path/nodes/$nodeId/complete` khi đã đăng nhập.
  /// Trả `true` nếu đồng bộ thành công; bỏ qua êm khi chưa đăng nhập hoặc lỗi mạng.
  Future<bool> submitStageCompletion({
    required int nodeId,
    required double score,
  }) async {
    if (AppConfig.fakeData || nodeId <= 0) return false;
    final token = await _storage.getToken();
    if (token == null || token.isEmpty) return false;

    try {
      await _api.post(
        '/path/nodes/$nodeId/complete',
        body: {'score': score},
      );
      return true;
    } catch (error) {
      debugPrint(
        'StageQuizRepository: bỏ qua lỗi đồng bộ /path/nodes/$nodeId/complete ($error).',
      );
      return false;
    }
  }

  List<String> _pickDistinctValues(
    List<Word> words, {
    required String exclude,
    required String Function(Word) selector,
    int maxCount = 3,
  }) {
    final values = <String>[];
    for (final word in words) {
      final value = selector(word).trim();
      if (value.isEmpty || value == exclude || values.contains(value)) {
        continue;
      }
      values.add(value);
      if (values.length >= maxCount) break;
    }
    return values;
  }

  ({List<String> options, int correctIndex}) _insertAtSlot(
    String correct,
    List<String> distractors,
    int seed,
  ) {
    final list = List<String>.from(distractors);
    final slot = seed % (list.length + 1);
    list.insert(slot, correct);
    return (options: List<String>.unmodifiable(list), correctIndex: slot);
  }
}
