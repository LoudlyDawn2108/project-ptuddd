import 'learning_event.dart';
import 'lesson.dart';

enum SrsCardType {
  hanziMeaning('hanzi_meaning'),
  audioHanzi('audio_hanzi'),
  pinyinWrite('pinyin_write');

  const SrsCardType(this.wire);

  final String wire;
}

class SrsCard {
  final String id;
  final Word word;
  final SrsCardType cardType;
  final double easeFactor;
  final int intervalDays;
  final int repetitions;
  final int lapses;
  final DateTime dueAt;
  final DateTime? lastReviewedAt;
  final DateTime updatedAt;

  const SrsCard({
    required this.id,
    required this.word,
    required this.cardType,
    required this.easeFactor,
    required this.intervalDays,
    required this.repetitions,
    required this.lapses,
    required this.dueAt,
    required this.lastReviewedAt,
    required this.updatedAt,
  });

  factory SrsCard.newForWord(Word word, SrsCardType type, {DateTime? now}) {
    final createdAt = now ?? DateTime.now();
    return SrsCard(
      id: newUuid(),
      word: word,
      cardType: type,
      easeFactor: 2.5,
      intervalDays: 0,
      repetitions: 0,
      lapses: 0,
      dueAt: createdAt,
      lastReviewedAt: null,
      updatedAt: createdAt,
    );
  }

  String get wordKey => word.key;

  SrsCard copyWithReview({
    required double easeFactor,
    required int intervalDays,
    required int repetitions,
    required int lapses,
    required DateTime dueAt,
    required DateTime reviewedAt,
  }) => SrsCard(
    id: id,
    word: word,
    cardType: cardType,
    easeFactor: easeFactor,
    intervalDays: intervalDays,
    repetitions: repetitions,
    lapses: lapses,
    dueAt: dueAt,
    lastReviewedAt: reviewedAt,
    updatedAt: reviewedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'word_key': wordKey,
    'lesson_code': word.lessonCode,
    'word_code': word.code,
    'card_type': cardType.wire,
    'ease_factor': easeFactor,
    'interval_days': intervalDays,
    'repetitions': repetitions,
    'lapses': lapses,
    'due_date': _dateOnly(dueAt),
    'last_reviewed_at': lastReviewedAt?.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
  };

  static String _dateOnly(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}
