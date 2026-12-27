import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/spaced_repetition/review_models.dart';
import '../../../../core/spaced_repetition/review_session.dart';
import '../../data/cards_repository.dart';
import '../../data/models/code_card.dart';
import '../../data/models/review.dart';
import 'code_cards_session_provider.dart';
import 'deck_cards_controller.dart';

typedef ReviewState = ReviewSessionState<ReviewItem>;

/// Sesja nauki jednej talii. Przebieg sesji: wspólny [ReviewSessionController].
class ReviewController extends AutoDisposeFamilyNotifier<ReviewState, int> with ReviewSessionController<ReviewItem> {
  int get _deckId => arg;

  CardsRepository get _repository => ref.read(cardsRepositoryProvider);

  @override
  ReviewState build(int deckId) {
    ref.onDispose(endSession);
    return ref.watch(codeCardsSessionProvider) ? startSession() : const ReviewState();
  }

  @override
  Future<List<ReviewItem>> fetchBatch(int limit) async =>
      (await _repository.getReviewBatch(_deckId, limit: limit)).items;

  @override
  Future<ReviewItem> submitRating(ReviewItem item, ReviewRating rating) =>
      _repository.reviewCard(_deckId, item.card.id, rating);

  /// Lista kart talii (ekran pod spodem) od razu pokazuje nowy termin i liczniki.
  @override
  void onReviewed(ReviewItem item) =>
      ref.read(deckCardsControllerProvider(_deckId).notifier).applyProgress(item.card);

  /// Karta poprawiona w edytorze w trakcie nauki.
  void applyEdit(int cardId, CardDraft draft) => updateQueued(
        cardId,
        (item) => ReviewItem(card: item.card.withContent(draft), nextIntervals: item.nextIntervals),
      );
}

final reviewControllerProvider =
    NotifierProvider.autoDispose.family<ReviewController, ReviewState, int>(ReviewController.new);
