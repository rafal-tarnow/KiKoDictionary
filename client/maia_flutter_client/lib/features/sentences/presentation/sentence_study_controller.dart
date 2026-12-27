import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/spaced_repetition/review_models.dart';
import '../../../core/spaced_repetition/review_session.dart';
import '../../auth/presentation/controllers/auth_controller.dart';
import '../data/sentence_model.dart';
import '../data/sentence_review_models.dart';
import '../data/sentences_repository.dart';
import 'sentences_provider.dart';

typedef SentenceStudyState = ReviewSessionState<SentenceReviewItem>;

/// Sesja nauki zdań. Przebieg sesji: wspólny z Code Cards [ReviewSessionController].
class SentenceStudyController extends AutoDisposeNotifier<SentenceStudyState>
    with ReviewSessionController<SentenceReviewItem> {
  SentencesRepository get _repository => ref.read(sentencesRepositoryProvider);

  @override
  SentenceStudyState build() {
    ref.onDispose(endSession);
    final isLoggedIn = ref.watch(authControllerProvider.select((s) => s.isAuthenticated));
    return isLoggedIn ? startSession() : const SentenceStudyState();
  }

  @override
  Future<List<SentenceReviewItem>> fetchBatch(int limit) => _repository.getReviewBatch(limit: limit);

  @override
  Future<SentenceReviewItem> submitRating(SentenceReviewItem item, ReviewRating rating) =>
      _repository.reviewSentence(item.id, rating);

  /// Lista zdań (ekran pod spodem) od razu pokazuje nowy termin i liczniki.
  @override
  void onReviewed(SentenceReviewItem item) =>
      ref.read(sentencesProvider.notifier).updateSentenceLocally(item.sentence);

  /// Zdanie poprawione w trakcie nauki.
  void applyEdit(Sentence sentence) => updateQueued(
        sentence.id,
        (item) => SentenceReviewItem(sentence: sentence, nextIntervals: item.nextIntervals),
      );
}

final sentenceStudyControllerProvider =
    NotifierProvider.autoDispose<SentenceStudyController, SentenceStudyState>(SentenceStudyController.new);
