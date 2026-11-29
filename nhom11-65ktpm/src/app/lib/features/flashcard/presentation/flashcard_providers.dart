import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/lesson_repository.dart';
import '../../../core/contracts/models/lesson.dart';
import '../../../core/contracts/models/srs_card.dart';
import '../../../core/contracts/srs_service.dart';

final flashcardDueCardsProvider = FutureProvider.autoDispose<List<SrsCard>>((
  ref,
) {
  ref.watch(srsDueCountProvider);
  return ref.watch(srsServiceProvider).dueCards(limit: 100);
});

final flashcardWordChoicesProvider = FutureProvider<List<Word>>((ref) async {
  final lessons = await ref.watch(lessonRepositoryProvider).lessons();
  return [for (final lesson in lessons) ...lesson.words];
});
