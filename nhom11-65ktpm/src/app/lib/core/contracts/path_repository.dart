import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/roadmap/data/api_path_repository.dart';
import '../config/app_config.dart';
import '../network/api_client.dart';
import 'auth_repository.dart';
import 'fakes/fake_path_repository.dart';
import 'lesson_repository.dart';
import 'models/learning_event.dart';
import 'models/path.dart';
import 'progress_service.dart';

export '../../features/roadmap/data/api_path_repository.dart';

/// Hợp đồng Lộ trình học (Bảo #29). Trang chủ (#31) gọi `loadPath()` rồi
/// `PathMap.nextNode()`.
abstract class PathRepository {
  Future<PathMap> loadPath();
}

/// Theo dõi `learningEventsProvider` và `currentUserProvider` để bản đồ tự cập
/// nhật khi người dùng đăng nhập/đăng xuất hoặc có sự kiện học tập mới.
final pathRepositoryProvider = Provider<PathRepository>((ref) {
  final lessons = ref.watch(lessonRepositoryProvider);
  final events =
      ref.watch(learningEventsProvider).value ?? const <LearningEvent>[];
  final fallback = FakePathRepository(lessons, events);
  if (AppConfig.fakeData) return fallback;
  ref.watch(currentUserProvider.select((user) => user.asData?.value?.id));
  final apiClient = ref.watch(apiClientProvider);
  return ApiPathRepository(apiClient, fallback);
});