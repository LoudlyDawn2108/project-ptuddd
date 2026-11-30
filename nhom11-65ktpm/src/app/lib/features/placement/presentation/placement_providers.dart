import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/models/quiz.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../data/placement_repository.dart';

final placementRepositoryProvider = Provider<PlacementRepository>((ref) {
  return PlacementRepository(
    ref.watch(apiClientProvider),
    ref.watch(secureStorageProvider),
  );
});

final placementQuestionsProvider = FutureProvider<List<QuizQuestion>>((ref) {
  return ref.watch(placementRepositoryProvider).loadQuestions();
});
