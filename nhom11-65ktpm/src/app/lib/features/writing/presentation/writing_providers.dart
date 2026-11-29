import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/contracts.dart';

/// List of available Hanzi characters for writing practice.
final availableHanziProvider = FutureProvider<List<String>>((ref) {
  return ref.watch(hanziRepositoryProvider).available();
});

/// Stroke and median data for a single Hanzi character.
final hanziStrokesProvider = FutureProvider.family<HanziStrokes?, String>((
  ref,
  hanzi,
) {
  return ref.watch(hanziRepositoryProvider).strokes(hanzi);
});

/// Pinyin display string for a single Hanzi character.
final hanziPinyinProvider = FutureProvider.family<String, String>((ref, hanzi) {
  return ref.watch(pinyinServiceProvider).toPinyin(hanzi);
});
