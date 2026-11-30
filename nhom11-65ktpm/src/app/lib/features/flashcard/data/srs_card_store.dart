import 'dart:convert';

import 'package:sqflite/sqflite.dart' as sqflite;

import '../../../core/contracts/models/lesson.dart';
import '../../../core/contracts/models/srs_card.dart';
import '../../../core/storage/database_helper.dart';

abstract interface class SrsCardStore {
  Future<SrsCard?> get(String id);
  Future<SrsCard?> getByWordAndType(String wordKey, SrsCardType type);
  Future<List<SrsCard>> all();
  Future<void> put(SrsCard card);
}

class MemorySrsCardStore implements SrsCardStore {
  final _cards = <String, SrsCard>{};

  @override
  Future<SrsCard?> get(String id) async => _cards[id];

  @override
  Future<SrsCard?> getByWordAndType(String wordKey, SrsCardType type) async {
    for (final card in _cards.values) {
      if (card.wordKey == wordKey && card.cardType == type) return card;
    }
    return null;
  }

  @override
  Future<List<SrsCard>> all() async => List.unmodifiable(_cards.values);

  @override
  Future<void> put(SrsCard card) async {
    _cards[card.id] = card;
  }
}

/// Kho lưu thẻ SRS bền vững trên SQLite (`local_srs_cards`).
/// Tự động dự phòng bằng [MemorySrsCardStore] khi chạy widget test không có sqflite.
class SqliteSrsCardStore implements SrsCardStore {
  final DatabaseHelper _databaseHelper;
  final MemorySrsCardStore _fallback = MemorySrsCardStore();

  SqliteSrsCardStore(this._databaseHelper);

  @override
  Future<SrsCard?> get(String id) async {
    final db = await _databaseHelper.openIfAvailable();
    if (db == null) return _fallback.get(id);

    final rows = await db.query(
      'local_srs_cards',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  @override
  Future<SrsCard?> getByWordAndType(String wordKey, SrsCardType type) async {
    final db = await _databaseHelper.openIfAvailable();
    if (db == null) return _fallback.getByWordAndType(wordKey, type);

    final rows = await db.query(
      'local_srs_cards',
      where: 'word_key = ? AND card_type = ?',
      whereArgs: [wordKey, type.wire],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  @override
  Future<List<SrsCard>> all() async {
    final db = await _databaseHelper.openIfAvailable();
    if (db == null) return _fallback.all();

    final rows = await db.query('local_srs_cards');
    return rows.map(_fromRow).toList();
  }

  @override
  Future<void> put(SrsCard card) async {
    final db = await _databaseHelper.openIfAvailable();
    if (db == null) {
      await _fallback.put(card);
      return;
    }

    await db.insert(
      'local_srs_cards',
      _toRow(card),
      conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
    );
  }

  Map<String, Object?> _toRow(SrsCard card) => {
    'id': card.id,
    'word_key': card.wordKey,
    'lesson_code': card.word.lessonCode,
    'word_code': card.word.code,
    'card_type': card.cardType.wire,
    'ease_factor': card.easeFactor,
    'interval_days': card.intervalDays,
    'repetitions': card.repetitions,
    'lapses': card.lapses,
    'due_date': card.dueAt.toUtc().toIso8601String(),
    'last_reviewed_at': card.lastReviewedAt?.toUtc().toIso8601String(),
    'updated_at': card.updatedAt.toUtc().toIso8601String(),
    'word_json': jsonEncode(card.word.toJson()),
  };

  SrsCard _fromRow(Map<String, Object?> row) {
    final wordJson =
        jsonDecode(row['word_json'] as String) as Map<String, dynamic>;
    final word = Word.fromJson(
      wordJson,
      lessonCode: row['lesson_code'] as String,
    );
    final cardTypeWire = row['card_type'] as String;
    final cardType = SrsCardType.values.firstWhere(
      (type) => type.wire == cardTypeWire,
      orElse: () => throw StateError('Unknown SrsCardType: $cardTypeWire'),
    );
    final lastReviewedRaw = row['last_reviewed_at'] as String?;

    return SrsCard(
      id: row['id'] as String,
      word: word,
      cardType: cardType,
      easeFactor: (row['ease_factor'] as num).toDouble(),
      intervalDays: (row['interval_days'] as num).toInt(),
      repetitions: (row['repetitions'] as num).toInt(),
      lapses: (row['lapses'] as num).toInt(),
      dueAt: DateTime.parse(row['due_date'] as String).toLocal(),
      lastReviewedAt: lastReviewedRaw == null
          ? null
          : DateTime.parse(lastReviewedRaw).toLocal(),
      updatedAt: DateTime.parse(row['updated_at'] as String).toLocal(),
    );
  }
}
