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
  /// Karty bieżącej strony (najnowsze na górze).
  final List<CodeCard> cards;
  final int currentPage;
  final int totalPages;

  /// Rośnie, gdy lista ma się pokazać od góry (inna strona, nowa karta).
  final int scrollToTopCount;
  final bool isLoading;

  /// Błąd ładowania listy (pokazywany jako pasek z przyciskiem "Retry").
  final String? errorMessage;

  const DeckCardsState({
    this.cards = const [],
    this.currentPage = 1,
    this.totalPages = 1,
    this.scrollToTopCount = 0,
    this.isLoading = false,
    this.errorMessage,
  });

  bool get isFirstPage => currentPage <= 1;

  bool get isLastPage => currentPage >= totalPages;

  /// Czy karta z pozycji [index] bieżącej strony jest pierwsza w całej talii.
  bool isFirstOverall(int index) => isFirstPage && index == 0;

  /// Czy karta z pozycji [index] bieżącej strony jest ostatnia w całej talii.
  bool isLastOverall(int index) => isLastPage && index == cards.length - 1;

  CodeCard? findById(int id) {
    for (final card in cards) {
      if (card.id == id) return card;
    }
    return null;
  }

  DeckCardsState copyWith({
    List<CodeCard>? cards,
    int? currentPage,
    int? totalPages,
    int? scrollToTopCount,
    bool? isLoading,
    String? errorMessage,
  }) {
    return DeckCardsState(
      cards: cards ?? this.cards,
      currentPage: currentPage ?? this.currentPage,
      totalPages: totalPages ?? this.totalPages,
      scrollToTopCount: scrollToTopCount ?? this.scrollToTopCount,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage, // celowo bez fallbacku - każda zmiana stanu czyści błąd
    );
  }

  @override
  List<Object?> get props => [cards, currentPage, totalPages, scrollToTopCount, isLoading, errorMessage];
}

/// Karty jednej talii, strona po stronie. `family` -> osobny stan per talia,
/// `autoDispose` -> stan jest zwalniany po wyjściu z talii.
class DeckCardsController extends AutoDisposeFamilyNotifier<DeckCardsState, int> {
  static const int perPage = 10;

  int _session = 0;

  /// Numer ostatniego ładowania - przy szybkim przechodzeniu między stronami liczy się tylko najnowsze.
  int _loadRequest = 0;

  int get _deckId => arg;

  CardsRepository get _repository => ref.read(cardsRepositoryProvider);

  @override
  DeckCardsState build(int deckId) {
    _session++;
    // Po wyjściu z talii (autoDispose) spóźnione odpowiedzi API są ignorowane
    ref.onDispose(() => _session++);
    final isAuthenticated = ref.watch(codeCardsSessionProvider);
    if (!isAuthenticated) return const DeckCardsState();

    Future.microtask(refresh);
    return const DeckCardsState(isLoading: true);
  }

  /// Bieżąca strona od nowa, razem z licznikami talii.
  Future<void> refresh() => _reload(state.currentPage);

  Future<void> nextPage() async {
    if (!state.isLastPage) await loadPage(state.currentPage + 1);
  }

  Future<void> previousPage() async {
    if (!state.isFirstPage) await loadPage(state.currentPage - 1);
  }

  Future<void> loadPage(int page, {bool scrollToTop = false}) async {
    final session = _session;
    final request = ++_loadRequest;
    bool isOutdated() => session != _session || request != _loadRequest;

    state = state.copyWith(isLoading: true);
    try {
      var target = page;
      var result = await _repository.getCards(_deckId, page: target, perPage: perPage);
      if (isOutdated()) return;
      if (result.cards.isEmpty && target > result.totalPages) {
        // Strona przestała istnieć (np. usunięto z niej ostatnią kartę) - pokazujemy ostatnią
        target = result.totalPages;
        result = await _repository.getCards(_deckId, page: target, perPage: perPage);
        if (isOutdated()) return;
      }
      final showTop = scrollToTop || target != state.currentPage;
      state = state.copyWith(
        cards: result.cards,
        scrollToTopCount: state.scrollToTopCount + (showTop ? 1 : 0),
        currentPage: target,
        totalPages: result.totalPages,
        isLoading: false,
      );
    } catch (e) {
      if (isOutdated()) return;
      state = state.copyWith(isLoading: false, errorMessage: ApiErrorHandler.getErrorMessage(e));
    }
  }

  /// Nowa karta trafia na górę listy, więc pokazujemy początek pierwszej strony.
  Future<ActionResult> createCard(CardDraft draft) {
    return _changeAndReload(() => _repository.createCard(_deckId, draft), showTop: true);
  }

  Future<ActionResult> deleteCard(int cardId) {
    return _changeAndReload(() => _repository.deleteCard(_deckId, cardId));
  }

  /// Na samą górę talii (początek pierwszej strony) - także z dalszych stron.
  Future<ActionResult> moveToTop(int cardId) {
    return _changeAndReload(() => _repository.moveToTop(_deckId, cardId));
  }

  /// Na sam koniec talii (dół ostatniej strony).
  Future<ActionResult> moveToBottom(int cardId) {
    return _changeAndReload(() => _repository.moveToBottom(_deckId, cardId));
  }

  Future<ActionResult> updateCard(int cardId, CardDraft draft) async {
    final session = _session;
    try {
      final updated = await _repository.updateCard(_deckId, cardId, draft);
      if (session == _session) _replace(updated);
      return const ActionSuccess();
    } catch (e) {
      return ActionFailure(ApiErrorHandler.getErrorMessage(e));
    }
  }

  Future<ActionResult> resetProgress(int cardId) async {
    final session = _session;
    try {
      final updated = await _repository.resetProgress(_deckId, cardId);
      if (session == _session) applyProgress(updated);
      return const ActionSuccess();
    } catch (e) {
      return ActionFailure(ApiErrorHandler.getErrorMessage(e));
    }
  }

  /// Przeciąganie w obrębie bieżącej strony. Indeksy z `ReorderableListView.onReorderItem`.
  Future<ActionResult> reorderCards(int oldIndex, int newIndex) async {
    final result = reorderList(state.cards, oldIndex, newIndex);
    if (result == null) return const ActionSuccess();

    final session = _session;
    final page = state.currentPage;
    final previous = state.cards;
    state = state.copyWith(cards: result.items); // UI nie "skacze" w oczekiwaniu na serwer
    try {
      final updated = await _repository.reorderCard(
        _deckId,
        result.moved.id,
        previousId: result.previous?.id,
        nextId: result.next?.id,
      );
      if (session == _session) _replace(updated);
      return const ActionSuccess();
    } catch (e) {
      if (session != _session) return const ActionSuccess();
      if (state.currentPage == page) state = state.copyWith(cards: previous);
      await refresh(); // Synchronizacja z serwerem po nieudanej operacji
      return ActionFailure(ApiErrorHandler.getErrorMessage(e));
    }
  }

  /// Nowy stan powtórek karty (ocena w trybie nauki, reset postępu).
  /// Karta może być na innej stronie - liczniki talii odświeżamy zawsze.
  void applyProgress(CodeCard updated) {
    _replace(updated);
    ref.read(decksControllerProvider.notifier).refreshDeck(_deckId);
  }

  void _replace(CodeCard updated) {
    if (state.findById(updated.id) == null) return;
    state = state.copyWith(cards: [for (final card in state.cards) card.id == updated.id ? updated : card]);
  }

  /// Zmiana, po której karty przesuwają się między stronami - stronę pobieramy od nowa.
  Future<ActionResult> _changeAndReload(Future<void> Function() change, {bool showTop = false}) async {
    final session = _session;
    try {
      await change();
    } catch (e) {
      return ActionFailure(ApiErrorHandler.getErrorMessage(e));
    }
    if (session == _session) await _reload(showTop ? 1 : state.currentPage, scrollToTop: showTop);
    return const ActionSuccess();
  }

  Future<void> _reload(int page, {bool scrollToTop = false}) async {
    await Future.wait([
      loadPage(page, scrollToTop: scrollToTop),
      ref.read(decksControllerProvider.notifier).refreshDeck(_deckId),
    ]);
  }
}

final deckCardsControllerProvider =
    NotifierProvider.autoDispose.family<DeckCardsController, DeckCardsState, int>(DeckCardsController.new);

/// Karta otwarta w edytorze: z bieżącej strony listy, a gdy jej tam nie ma (wejście z linku) - z serwera.
final editedCardProvider = FutureProvider.autoDispose.family<CodeCard, ({int deckId, int cardId})>((ref, key) {
  ref.watch(codeCardsSessionProvider); // po odświeżeniu sesji ponawia nieudane pobranie
  return ref.read(deckCardsControllerProvider(key.deckId)).findById(key.cardId) ??
      ref.read(cardsRepositoryProvider).getCard(key.deckId, key.cardId);
});
