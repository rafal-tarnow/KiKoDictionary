import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_error_handler.dart';
import '../../../../core/utils/list_reorder.dart';
import '../../data/decks_repository.dart';
import '../../data/models/deck.dart';
import '../../domain/action_result.dart';
import 'code_cards_session_provider.dart';

class DecksState extends Equatable {
  final List<Deck> decks;
  final bool isLoading;

  /// Błąd ładowania listy (pokazywany jako pasek z przyciskiem "Retry").
  final String? errorMessage;

  const DecksState({this.decks = const [], this.isLoading = false, this.errorMessage});

  Deck? findById(int id) {
    for (final deck in decks) {
      if (deck.id == id) return deck;
    }
    return null;
  }

  DecksState copyWith({List<Deck>? decks, bool? isLoading, String? errorMessage}) {
    return DecksState(
      decks: decks ?? this.decks,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage, // celowo bez fallbacku - każda zmiana stanu czyści błąd
    );
  }

  @override
  List<Object?> get props => [decks, isLoading, errorMessage];
}

class DecksController extends Notifier<DecksState> {
  /// Zwiększany przy każdej zmianie sesji. Odpowiedź, która przyjdzie po
  /// wylogowaniu (lub zalogowaniu innego usera), jest ignorowana.
  int _session = 0;

  /// Numer ostatniego odświeżenia danej talii - spóźniona, starsza odpowiedź jest pomijana.
  final Map<int, int> _refreshRequests = {};

  DecksRepository get _repository => ref.read(decksRepositoryProvider);

  @override
  DecksState build() {
    _session++;
    final isAuthenticated = ref.watch(codeCardsSessionProvider);
    if (!isAuthenticated) return const DecksState();

    Future.microtask(loadDecks);
    return const DecksState(isLoading: true);
  }

  Future<void> loadDecks() async {
    final session = _session;
    state = state.copyWith(isLoading: true);
    try {
      final decks = await _repository.getDecks();
      if (session != _session) return;
      state = state.copyWith(decks: decks, isLoading: false);
    } catch (e) {
      if (session != _session) return;
      state = state.copyWith(isLoading: false, errorMessage: ApiErrorHandler.getErrorMessage(e));
    }
  }

  Future<ActionResult> createDeck(DeckDraft draft) async {
    final session = _session;
    try {
      final created = await _repository.createDeck(draft);
      if (session == _session) state = state.copyWith(decks: [...state.decks, created]);
      return const ActionSuccess();
    } catch (e) {
      return ActionFailure(ApiErrorHandler.getErrorMessage(e));
    }
  }

  Future<ActionResult> updateDeck(int deckId, DeckDraft draft) async {
    final session = _session;
    try {
      final updated = await _repository.updateDeck(deckId, draft);
      if (session == _session) _replace(updated);
      return const ActionSuccess();
    } catch (e) {
      return ActionFailure(ApiErrorHandler.getErrorMessage(e));
    }
  }

  Future<ActionResult> deleteDeck(int deckId) async {
    final session = _session;
    final previous = state.decks;
    // Optymistycznie: znika od razu, w razie błędu wraca na miejsce
    state = state.copyWith(decks: previous.where((deck) => deck.id != deckId).toList());
    try {
      await _repository.deleteDeck(deckId);
      return const ActionSuccess();
    } catch (e) {
      if (session == _session) state = state.copyWith(decks: previous);
      return ActionFailure(ApiErrorHandler.getErrorMessage(e));
    }
  }

  /// Indeksy z `ReorderableListView.onReorderItem`.
  Future<ActionResult> reorderDecks(int oldIndex, int newIndex) async {
    final result = reorderList(state.decks, oldIndex, newIndex);
    if (result == null) return const ActionSuccess();

    final session = _session;
    final previous = state.decks;
    state = state.copyWith(decks: result.items); // UI nie "skacze" w oczekiwaniu na serwer

    try {
      final updated = await _repository.reorderDeck(
        result.moved.id,
        previousId: result.previous?.id,
        nextId: result.next?.id,
      );
      if (session == _session) _replace(updated);
      return const ActionSuccess();
    } catch (e) {
      if (session != _session) return const ActionSuccess();
      state = state.copyWith(decks: previous);
      await loadDecks(); // Synchronizacja z serwerem po nieudanej operacji
      return ActionFailure(ApiErrorHandler.getErrorMessage(e));
    }
  }

  /// Pobiera świeże liczniki talii (karty, zaległe, nowe, najbliższa powtórka).
  /// Liczy je serwer - lista kart jest stronicowana, więc aplikacja nie zna całej talii.
  Future<void> refreshDeck(int deckId) async {
    if (state.findById(deckId) == null) return; // lista talii jeszcze się ładuje - przyniesie liczniki sama
    final session = _session;
    final request = _refreshRequests[deckId] = (_refreshRequests[deckId] ?? 0) + 1;
    try {
      final deck = await _repository.getDeck(deckId);
      if (session == _session && request == _refreshRequests[deckId]) _replace(deck);
    } catch (_) {
      // Liczniki to dodatek: zostają poprzednie, a błąd sieci pokaże sama lista kart
    }
  }

  void _replace(Deck updated) {
    state = state.copyWith(
      decks: [for (final deck in state.decks) deck.id == updated.id ? updated : deck],
    );
  }
}

final decksControllerProvider = NotifierProvider<DecksController, DecksState>(DecksController.new);
