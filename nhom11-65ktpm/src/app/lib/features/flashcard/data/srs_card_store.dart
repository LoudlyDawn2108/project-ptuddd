import '../../../core/contracts/models/srs_card.dart';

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
