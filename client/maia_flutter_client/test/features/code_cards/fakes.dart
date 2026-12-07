import 'package:dio/dio.dart';
import 'package:maia_flutter_client/features/code_cards/data/cards_repository.dart';
import 'package:maia_flutter_client/features/code_cards/data/decks_repository.dart';
import 'package:maia_flutter_client/features/code_cards/data/models/code_card.dart';
import 'package:maia_flutter_client/features/code_cards/data/models/deck.dart';
import 'package:maia_flutter_client/features/code_cards/data/models/review.dart';

final _createdAt = DateTime.utc(2026, 1, 1);

Deck buildDeck(int id, {String? name, int cards = 0, int due = 0, int newCards = 0, String? codeLanguage}) {
  return Deck(
    id: id,
    name: name ?? 'Deck $id',
    description: null,
    color: '#673AB7',
    codeLanguage: codeLanguage,
    position: id * 1000.0,
    cardCount: cards,
    dueCount: due,
    newCount: newCards,
    createdAt: _createdAt,
    updatedAt: _createdAt,
  );
}

CodeCard buildCard(
  int id, {
  int deckId = 1,
  String? question,
  String? answer,
  DateTime? dueAt,
  int repetitions = 0,
  int lapses = 0,
}) {
  return CodeCard(
    id: id,
    deckId: deckId,
    question: question ?? 'Question $id',
    answer: answer ?? 'Answer $id',
    position: id * 1000.0,
    dueAt: dueAt,
    intervalDays: 0,
    easeFactor: 2.5,
    repetitions: repetitions,
    lapses: lapses,
    lastReviewedAt: null,
    createdAt: _createdAt,
    updatedAt: _createdAt,
  );
}

const defaultPreview = IntervalPreview({
  ReviewRating.again: Duration(minutes: 10),
  ReviewRating.hard: Duration(hours: 12),
  ReviewRating.good: Duration(days: 1),
  ReviewRating.easy: Duration(days: 4),
});

DioException serverError() {
  final options = RequestOptions(path: '/');
  return DioException(
    requestOptions: options,
    type: DioExceptionType.badResponse,
    response: Response(requestOptions: options, statusCode: 500, data: {'detail': 'Boom'}),
  );
}

/// Repozytorium talii w pamięci.
class FakeDecksRepository implements DecksRepository {
  List<Deck> decks;
  bool shouldFail = false;

  FakeDecksRepository(this.decks);

  void _maybeFail() {
    if (shouldFail) throw serverError();
  }

  @override
  Future<List<Deck>> getDecks() async {
    _maybeFail();
    return List.of(decks);
  }

  @override
  Future<Deck> createDeck(DeckDraft draft) async {
    _maybeFail();
    final deck = buildDeck(decks.length + 100, name: draft.name, codeLanguage: draft.codeLanguage);
    decks = [...decks, deck];
    return deck;
  }

  @override
  Future<Deck> updateDeck(int deckId, DeckDraft draft) async {
    _maybeFail();
    return buildDeck(deckId, name: draft.name, codeLanguage: draft.codeLanguage);
  }

  @override
  Future<void> deleteDeck(int deckId) async {
    _maybeFail();
    decks = decks.where((deck) => deck.id != deckId).toList();
  }

  @override
  Future<Deck> reorderDeck(int deckId, {int? previousId, int? nextId}) async {
    _maybeFail();
    return decks.firstWhere((deck) => deck.id == deckId);
  }
}

/// Repozytorium kart + sesji nauki w pamięci; zapisuje wywołania.
class FakeCardsRepository implements CardsRepository {
  List<CodeCard> cards;
  bool shouldFail = false;
  final List<CardDraft> created = [];
  final List<({int cardId, ReviewRating rating})> reviews = [];
  final List<String> actions = [];

  /// Kolejne paczki zwracane przez `getReviewBatch` (pusta lista = koniec).
  final List<List<CodeCard>> reviewBatches;

  FakeCardsRepository(this.cards, {List<List<CodeCard>>? reviewBatches}) : reviewBatches = reviewBatches ?? [];

  void _maybeFail() {
    if (shouldFail) throw serverError();
  }

  CodeCard _find(int cardId) => cards.firstWhere((card) => card.id == cardId);

  @override
  Future<List<CodeCard>> getCards(int deckId) async {
    _maybeFail();
    return cards.where((card) => card.deckId == deckId).toList();
  }

  @override
  Future<CodeCard> createCard(int deckId, CardDraft draft, {bool atTop = false}) async {
    _maybeFail();
    created.add(draft);
    final card = buildCard(cards.length + 100, deckId: deckId, question: draft.question, answer: draft.answer);
    cards = atTop ? [card, ...cards] : [...cards, card];
    return card;
  }

  @override
  Future<CodeCard> updateCard(int deckId, int cardId, CardDraft draft) async {
    _maybeFail();
    final updated = buildCard(cardId, deckId: deckId, question: draft.question, answer: draft.answer);
    cards = [for (final card in cards) card.id == cardId ? updated : card];
    return updated;
  }

  @override
  Future<void> deleteCard(int deckId, int cardId) async {
    _maybeFail();
    cards = cards.where((card) => card.id != cardId).toList();
  }

  @override
  Future<CodeCard> reorderCard(int deckId, int cardId, {int? previousId, int? nextId}) async {
    _maybeFail();
    actions.add('reorder $cardId prev=$previousId next=$nextId');
    return _find(cardId);
  }

  @override
  Future<CodeCard> moveToTop(int deckId, int cardId) async {
    _maybeFail();
    actions.add('top $cardId');
    return _find(cardId);
  }

  @override
  Future<CodeCard> moveToBottom(int deckId, int cardId) async {
    _maybeFail();
    actions.add('bottom $cardId');
    return _find(cardId);
  }

  @override
  Future<CodeCard> resetProgress(int deckId, int cardId) async {
    _maybeFail();
    actions.add('reset $cardId');
    return buildCard(cardId, deckId: deckId);
  }

  @override
  Future<ReviewBatch> getReviewBatch(int deckId, {int limit = 20}) async {
    _maybeFail();
    final batch = reviewBatches.isEmpty ? <CodeCard>[] : reviewBatches.removeAt(0);
    return ReviewBatch(
      deckId: deckId,
      dueCount: 0,
      newCount: batch.length,
      items: [for (final card in batch) ReviewItem(card: card, nextIntervals: defaultPreview)],
    );
  }

  @override
  Future<ReviewItem> reviewCard(int deckId, int cardId, ReviewRating rating) async {
    _maybeFail();
    reviews.add((cardId: cardId, rating: rating));
    final original = _find(cardId);
    final reviewed = buildCard(
      cardId,
      deckId: deckId,
      question: original.question,
      answer: original.answer,
      dueAt: DateTime.now().add(rating == ReviewRating.again ? const Duration(minutes: 10) : const Duration(days: 1)),
      repetitions: rating == ReviewRating.again ? 0 : 1,
    );
    return ReviewItem(card: reviewed, nextIntervals: defaultPreview);
  }
}
