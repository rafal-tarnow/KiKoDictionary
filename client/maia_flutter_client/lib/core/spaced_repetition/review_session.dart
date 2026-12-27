import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import '../network/api_error_handler.dart';
import 'review_models.dart';

/// Stan sesji nauki, wspólny dla fiszek i zdań.
class ReviewSessionState<T extends ReviewEntry> extends Equatable {
  /// Kolejka do pokazania; pierwszy element to bieżący.
  final List<T> queue;
  final bool isRevealed;
  final bool isLoading;
  final bool isSubmitting;
  final String? errorMessage;

  /// Statystyki bieżącej sesji (ekran podsumowania).
  final int reviewedCount;
  final int againCount;

  const ReviewSessionState({
    this.queue = const [],
    this.isRevealed = false,
    this.isLoading = false,
    this.isSubmitting = false,
    this.errorMessage,
    this.reviewedCount = 0,
    this.againCount = 0,
  });

  T? get current => queue.isEmpty ? null : queue.first;

  int get totalCount => reviewedCount + queue.length;

  ReviewSessionState<T> copyWith({
    List<T>? queue,
    bool? isRevealed,
    bool? isLoading,
    bool? isSubmitting,
    String? errorMessage,
    int? reviewedCount,
    int? againCount,
  }) {
    return ReviewSessionState<T>(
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

/// Przebieg sesji nauki (spaced repetition) dla kontrolera Riverpod.
///
/// Elementy przychodzą paczkami (najpierw zaległe, potem nowe). Oceniony "Again"
/// wraca na koniec kolejki, żeby powtórzyć go jeszcze w tej sesji.
/// Terminy powtórek liczy serwer - tutaj jest tylko kolejka i to, co widać na ekranie.
mixin ReviewSessionController<T extends ReviewEntry> {
  static const int batchSize = 20;

  int _session = 0;

  // Dostarcza je Notifier z Riverpod
  ReviewSessionState<T> get state;
  set state(ReviewSessionState<T> value);

  @protected
  Future<List<T>> fetchBatch(int limit);

  @protected
  Future<T> submitRating(T item, ReviewRating rating);

  /// Element z nowym terminem - do odświeżenia listy pod ekranem nauki.
  @protected
  void onReviewed(T item);

  /// Stan początkowy zwracany z `build()`; pierwsza paczka ładuje się zaraz potem.
  @protected
  ReviewSessionState<T> startSession() {
    Future.microtask(loadBatch);
    return ReviewSessionState<T>(isLoading: true);
  }

  /// Do `ref.onDispose`: odpowiedzi serwera z porzuconej sesji są ignorowane.
  @protected
  void endSession() => _session++;

  /// Dobiera kolejną paczkę z serwera (bez duplikatów z bieżącej kolejki).
  Future<void> loadBatch() async {
    final session = _session;
    state = state.copyWith(isLoading: true);
    try {
      final batch = await fetchBatch(batchSize);
      if (session != _session) return;
      final queuedIds = {for (final item in state.queue) item.id};
      state = state.copyWith(
        queue: [...state.queue, ...batch.where((item) => !queuedIds.contains(item.id))],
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

  /// Treść poprawiona w trakcie nauki: kolejka i odsłonięta odpowiedź zostają.
  @protected
  void updateQueued(int id, T Function(T item) update) {
    state = state.copyWith(queue: [for (final item in state.queue) item.id == id ? update(item) : item]);
  }

  /// Zapisuje ocenę bieżącego elementu. Zwraca komunikat błędu albo `null`, gdy się udało.
  Future<String?> rate(ReviewRating rating) async {
    final current = state.current;
    if (current == null || !state.isRevealed || state.isSubmitting) return null;

    final session = _session;
    state = state.copyWith(isSubmitting: true);
    try {
      final reviewed = await submitRating(current, rating);
      if (session != _session) return null;
      onReviewed(reviewed);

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
      return null;
    } catch (e) {
      if (session == _session) state = state.copyWith(isSubmitting: false);
      return ApiErrorHandler.getErrorMessage(e);
    }
  }
}
