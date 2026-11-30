import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../network/api_client.dart';
import 'api_path_repository.dart';
import 'fakes/fake_path_repository.dart';
import 'lesson_repository.dart';
import 'models/learning_event.dart';
import 'models/path.dart';
import 'progress_service.dart';

abstract class PathRepository {
  Future<PathMap> loadPath();
}

final pathRepositoryProvider = Provider<PathRepository>((ref) {
  if (AppConfig.fakeData) {
    final lessons = ref.watch(lessonRepositoryProvider);
    final events =
        ref.watch(learningEventsProvider).value ?? const <LearningEvent>[];

    return FakePathRepository(lessons, events);
  }

  return ApiPathRepository(ref.watch(apiClientProvider));
});
