import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/contracts/lesson_repository.dart';
import '../../../core/contracts/models/lesson.dart';
import '../../../core/contracts/progress_service.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../domain/badges.dart';

/// Danh mục định nghĩa các huy hiệu (có thể override trong test).
final badgeCatalogProvider = Provider<List<BadgeDefinition>>(
  (ref) => badgeCatalog,
);

/// Danh sách bài học phục vụ kiểm tra huy hiệu hoàn thành HSK 1.
final badgeLessonsProvider = FutureProvider<List<Lesson>>(
  (ref) => ref.watch(lessonRepositoryProvider).lessons(),
);

/// Trạng thái toàn bộ huy hiệu được tính từ sự kiện học tập và bài học.
final badgesProvider = Provider<AsyncValue<List<BadgeStatus>>>((ref) {
  final catalog = ref.watch(badgeCatalogProvider);
  final lessonsAsync = ref.watch(badgeLessonsProvider);
  final eventsAsync = ref.watch(learningEventsProvider);

  return lessonsAsync.when(
    data: (lessons) => eventsAsync.when(
      data: (events) => AsyncData(
        evaluateBadges(catalog: catalog, events: events, lessons: lessons),
      ),
      error: (error, stackTrace) => AsyncError(error, stackTrace),
      loading: () => const AsyncLoading(),
    ),
    error: (error, stackTrace) => AsyncError(error, stackTrace),
    loading: () => const AsyncLoading(),
  );
});

/// Lưu trữ bền vững danh sách ID huy hiệu đã hiển thị popup chúc mừng.
class SeenBadgesNotifier extends AsyncNotifier<Set<String>> {
  @override
  Future<Set<String>> build() async {
    final storage = ref.watch(secureStorageProvider);
    try {
      final raw = await storage.readString(AppConstants.seenBadgesKey);
      if (raw == null || raw.isEmpty) return const <String>{};
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.whereType<String>().toSet();
      }
    } catch (_) {
      // Trả về rỗng nếu storage chưa khả dụng hoặc dữ liệu bị lỗi.
    }
    return const <String>{};
  }

  /// Đánh dấu các huy hiệu đã được ăn mừng và lưu xuống [SecureStorageService].
  Future<void> markSeen(Iterable<String> badgeIds) async {
    final ids = badgeIds.toSet();
    if (ids.isEmpty) return;
    final current = state.asData?.value ?? await future;
    if (!ref.mounted) return;
    final next = <String>{...current, ...ids};
    if (next.length == current.length) return;
    state = AsyncData(next);
    final storage = ref.read(secureStorageProvider);
    try {
      final sorted = next.toList()..sort();
      await storage.writeString(AppConstants.seenBadgesKey, jsonEncode(sorted));
    } catch (_) {
      // Bỏ qua lỗi ghi nếu môi trường test không gắn plugin storage.
    }
  }
}

final seenBadgeIdsProvider =
    AsyncNotifierProvider<SeenBadgesNotifier, Set<String>>(
      SeenBadgesNotifier.new,
    );

/// Danh sách huy hiệu vừa mở khoá nhưng chưa hiển thị popup chúc mừng.
final unseenUnlockedBadgesProvider = Provider<List<BadgeStatus>>((ref) {
  final badges = ref.watch(badgesProvider).asData?.value;
  final seen = ref.watch(seenBadgeIdsProvider).asData?.value;
  if (badges == null || seen == null) return const <BadgeStatus>[];
  return [
    for (final status in badges)
      if (status.isUnlocked && !seen.contains(status.badge.id)) status,
  ];
});
