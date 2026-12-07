import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_error_handler.dart';
import '../../../../core/utils/list_reorder.dart';
import '../../data/cards_repository.dart';
import '../../data/models/code_card.dart';
import '../../domain/action_result.dart';
import 'code_cards_session_provider.dart';
import 'decks_controller.dart';

class DeckCardsState extends Equatable {
  final List<CodeCard> cards;
  final bool isLoading;

  /// Błąd ładowania listy (pokazywany jako pasek z przyciskiem "Retry").
  final String? errorMessage;

  const DeckCardsState({this.cards = const [], this.isLoading = false, this.errorMessage});

  CodeCard? findById(int id) {
    for (final card in cards) {
      if (card.id == id) return card;
    }
    return null;
  }

  int get newCount => cards.where((card) => card.isNew).length;

  int dueCount(DateTime now) => cards.where((card) => card.isDue(now)).length;

  DeckCardsState copyWith({List<CodeCard>? cards, bool? isLoading, String? errorMessage}) {
    return DeckCardsState(
      cards: cards ?? this.cards,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage, // celowo bez fallbacku - każda zmiana stanu czyści błąd
    );
  }

  @override
  List<Object?> get props => [cards, isLoading, errorMessage];
}

/// Karty jednej talii. `family` -> osobny stan per talia,
/// `autoDispose` -> stan jest zwalniany po wyjściu z talii.
class DeckCardsController extends AutoDisposeFamilyNotifier<DeckCardsState, int> {
  int _session = 0;

  int get _deckId => arg;

  CardsRepository get _repository => ref.read(cardsRepositoryProvider);

  @override
  DeckCardsState build(int deckId) {
    _session++;
    // Po wyjściu z talii (autoDispose) spóźnione odpowiedzi API są ignorowane
    ref.onDispose(() => _session++);
    final isAuthenticated = ref.watch(codeCardsSessionProvider);
    if (!isAuthenticated) return const DeckCardsState();

    Future.microtask(loadCards);
    return const DeckCardsState(isLoading: true);
  }

  Future<void> loadCards() async {
    final session = _session;
    state = state.copyWith(isLoading: true);
    try {
      final cards = await _repository.getCards(_deckId);
      if (session != _session) return;
      _setCards(cards);
    } catch (e) {
      if (session != _session) return;
      state = state.copyWith(isLoading: false, errorMessage: ApiErrorHandler.getErrorMessage(e));
    }
  }

  Future<ActionResult> createCard(CardDraft draft, {bool atTop = false}) async {
    final session = _session;
    try {
      final created = await _repository.createCard(_deckId, draft, atTop: atTop);
      if (session == _session) _setCards(atTop ? [created, ...state.cards] : [...state.cards, created]);
      return const ActionSuccess();
    } catch (e) {
      return ActionFailure(ApiErrorHandler.getErrorMessage(e));
    }
  }

  Future<ActionResult> updateCard(int cardId, CardDraft draft) async {
    final session = _session;
    try {
      final updated = await _repository.updateCard(_deckId, cardId, draft);
      if (session == _session) applyServerCard(updated);
      return const ActionSuccess();
    } catch (e) {
      return ActionFailure(ApiErrorHandler.getErrorMessage(e));
    }
  }

  Future<ActionResult> deleteCard(int cardId) async {
    final session = _session;
    final previous = state.cards;
    _setCards(previous.where((card) => card.id != cardId).toList());
    try {
      await _repository.deleteCard(_deckId, cardId);
      return const ActionSuccess();
    } catch (e) {
      if (session == _session) _setCards(previous);
      return ActionFailure(ApiErrorHandler.getErrorMessage(e));
    }
  }

  /// Indeksy z `ReorderableListView.onReorderItem`.
  Future<ActionResult> reorderCards(int oldIndex, int newIndex) async {
    final result = reorderList(state.cards, oldIndex, newIndex);
    if (result == null) return const ActionSuccess();

    return _moveOptimistically(
      result.items,
      () => _repository.reorderCard(
        _deckId,
        result.moved.id,
        previousId: result.previous?.id,
        nextId: result.next?.id,
      ),
    );
  }

  Future<ActionResult> moveToTop(int cardId) {
    final index = state.cards.indexWhere((card) => card.id == cardId);
    if (index <= 0) return Future.value(const ActionSuccess());
    final reordered = [state.cards[index], ...state.cards.where((card) => card.id != cardId)];
    return _moveOptimistically(reordered, () => _repository.moveToTop(_deckId, cardId));
  }

  Future<ActionResult> moveToBottom(int cardId) {
    final index = state.cards.indexWhere((card) => card.id == cardId);
    if (index == -1 || index == state.cards.length - 1) return Future.value(const ActionSuccess());
    final reordered = [...state.cards.where((card) => card.id != cardId), state.cards[index]];
    return _moveOptimistically(reordered, () => _repository.moveToBottom(_deckId, cardId));
  }

  Future<ActionResult> resetProgress(int cardId) async {
    final session = _session;
    try {
      final updated = await _repository.resetProgress(_deckId, cardId);
      if (session == _session) applyServerCard(updated);
      return const ActionSuccess();
    } catch (e) {
      return ActionFailure(ApiErrorHandler.getErrorMessage(e));
    }
  }

  /// Aktualna wersja karty z serwera (np. po ocenie w trybie nauki).
  void applyServerCard(CodeCard updated) {
    if (state.findById(updated.id) == null) return;
    _setCards([for (final card in state.cards) card.id == updated.id ? updated : card]);
  }

  Future<ActionResult> _moveOptimistically(List<CodeCard> reordered, Future<CodeCard> Function() request) async {
    final session = _session;
    final previous = state.cards;
    _setCards(reordered); // UI nie "skacze" w oczekiwaniu na serwer
    try {
      final updated = await request();
      if (session == _session) applyServerCard(updated);
      return const ActionSuccess();
    } catch (e) {
      if (session != _session) return const ActionSuccess();
      _setCards(previous);
      await loadCards(); // Synchronizacja z serwerem po nieudanej operacji
      return ActionFailure(ApiErrorHandler.getErrorMessage(e));
    }
  }

  /// Każda zmiana listy aktualizuje też liczniki na kafelku talii.
  void _setCards(List<CodeCard> cards) {
    state = state.copyWith(cards: cards, isLoading: false);
    ref.read(decksControllerProvider.notifier).syncCardStats(
          _deckId,
          total: cards.length,
          due: state.dueCount(DateTime.now()),
          newCards: state.newCount,
        );
  }
}

final deckCardsControllerProvider =
    NotifierProvider.autoDispose.family<DeckCardsController, DeckCardsState, int>(DeckCardsController.new);
