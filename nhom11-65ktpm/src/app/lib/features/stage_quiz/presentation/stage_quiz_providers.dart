import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/lesson_repository.dart';
import '../../../core/contracts/models/quiz.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../data/stage_quiz_repository.dart';

final stageQuizRepositoryProvider = Provider<StageQuizRepository>((ref) {
  return StageQuizRepository(
    ref.watch(apiClientProvider),
    ref.watch(secureStorageProvider),
    ref.watch(lessonRepositoryProvider),
  );
});

final stageQuizQuestionsProvider =
    FutureProvider.family<List<QuizQuestion>, String>((ref, stageLevel) {
      return ref.watch(stageQuizRepositoryProvider).loadQuestions(stageLevel);
    });
