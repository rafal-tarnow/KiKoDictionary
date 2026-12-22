import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_error_handler.dart';
import '../../data/cards_repository.dart';
import '../../data/models/code_card.dart';
import '../../data/models/review.dart';
import '../../domain/action_result.dart';
import 'code_cards_session_provider.dart';
import 'deck_cards_controller.dart';

class ReviewState extends Equatable {
  /// Kolejka kart do pokazania; pierwsza to bieżąca.
  final List<ReviewItem> queue;
  final bool isRevealed;
  final bool isLoading;
  final bool isSubmitting;
  final String? errorMessage;

  /// Statystyki bieżącej sesji (ekran podsumowania).
  final int reviewedCount;
  final int againCount;

  const ReviewState({
    this.queue = const [],
    this.isRevealed = false,
    this.isLoading = false,
    this.isSubmitting = false,
    this.errorMessage,
    this.reviewedCount = 0,
    this.againCount = 0,
  });

  ReviewItem? get current => queue.isEmpty ? null : queue.first;

  /// Sesja zakończona: nic się nie ładuje i nie ma już kart do pokazania.
  bool get isFinished => !isLoading && errorMessage == null && queue.isEmpty;

  ReviewState copyWith({
    List<ReviewItem>? queue,
    bool? isRevealed,
    bool? isLoading,
    bool? isSubmitting,
    String? errorMessage,
    int? reviewedCount,
    int? againCount,
  }) {
    return ReviewState(
      queue: queue ?? this.queue,
      isRevealed: isRevealed ?? this.isRevealed,
      isLoading: isLoading ?? this.isLoading,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: errorMessage, // celowo bez fallbacku - każda zmiana stanu czyści błąd
      reviewedCount: reviewedCount ?? this.reviewedCount,
      againCount: againCount ?? this.againCount,
    );
  }

  @override
  List<Object?> get props => [queue, isRevealed, isLoading, isSubmitting, errorMessage, reviewedCount, againCount];
}

/// Sesja nauki jednej talii (spaced repetition).
///
/// Karty przychodzą paczkami (najpierw zaległe, potem nowe). Karta oceniona "Again"
/// wraca na koniec kolejki, żeby powtórzyć ją jeszcze w tej sesji.
class ReviewController extends AutoDisposeFamilyNotifier<ReviewState, int> {
  static const int batchSize = 20;

  int _session = 0;

  int get _deckId => arg;

  CardsRepository get _repository => ref.read(cardsRepositoryProvider);

  @override
  ReviewState build(int deckId) {
    _session++;
    ref.onDispose(() => _session++);
    final isAuthenticated = ref.watch(codeCardsSessionProvider);
    if (!isAuthenticated) return const ReviewState();

    Future.microtask(loadBatch);
    return const ReviewState(isLoading: true);
  }

  /// Dobiera kolejną paczkę kart z serwera (bez duplikatów z bieżącej kolejki).
  Future<void> loadBatch() async {
    final session = _session;
    state = state.copyWith(isLoading: true);
    try {
      final batch = await _repository.getReviewBatch(_deckId, limit: batchSize);
      if (session != _session) return;
      final queuedIds = {for (final item in state.queue) item.card.id};
      state = state.copyWith(
        queue: [...state.queue, ...batch.items.where((item) => !queuedIds.contains(item.card.id))],
        isLoading: false,
      );
    } catch (e) {
      if (session != _session) return;
      state = state.copyWith(isLoading: false, errorMessage: ApiErrorHandler.getErrorMessage(e));
    }
  }

  void reveal() {
    if (state.current == null || state.isRevealed) return;
    state = state.copyWith(isRevealed: true);
  }

  /// Karta poprawiona w edytorze w trakcie nauki: zmienia się tylko treść,
  /// kolejka i odsłonięta odpowiedź zostają.
  void applyEdit(int cardId, CardDraft draft) {
    state = state.copyWith(
      queue: [
        for (final item in state.queue)
          item.card.id == cardId
              ? ReviewItem(card: item.card.withContent(draft), nextIntervals: item.nextIntervals)
              : item,
      ],
    );
  }

  Future<ActionResult> rate(ReviewRating rating) async {
    final current = state.current;
    if (current == null || !state.isRevealed || state.isSubmitting) return const ActionSuccess();

    final session = _session;
    state = state.copyWith(isSubmitting: true);
    try {
      final reviewed = await _repository.reviewCard(_deckId, current.card.id, rating);
      if (session != _session) return const ActionSuccess();

      // Lista kart talii (ekran pod spodem) od razu pokazuje nowy termin i liczniki
      ref.read(deckCardsControllerProvider(_deckId).notifier).applyProgress(reviewed.card);

      final rest = state.queue.skip(1).toList();
      final isAgain = rating == ReviewRating.again;
      state = state.copyWith(
        queue: isAgain ? [...rest, reviewed] : rest,
        isRevealed: false,
        isSubmitting: false,
        reviewedCount: state.reviewedCount + 1,
        againCount: state.againCount + (isAgain ? 1 : 0),
      );
      if (state.queue.isEmpty) await loadBatch();
      return const ActionSuccess();
    } catch (e) {
      if (session == _session) state = state.copyWith(isSubmitting: false);
      return ActionFailure(ApiErrorHandler.getErrorMessage(e));
    }
  }
}

final reviewControllerProvider =
    NotifierProvider.autoDispose.family<ReviewController, ReviewState, int>(ReviewController.new);
