import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../player/presentation/player_controller.dart';
import '../data/sentence_update_model.dart';
import '../data/sentences_repository.dart';
import 'sentence_study_controller.dart';
import 'sentences_provider.dart';
import '../../../core/network/api_error_handler.dart';

// Używamy StateNotifier do zarządzania stanem asynchronicznym (loading/error/data)
// AsyncValue<void> informuje UI czy trwa zapisywanie.
class EditSentenceController extends StateNotifier<AsyncValue<void>> {
  final SentencesRepository _repository;
  final Ref _ref;

  EditSentenceController(this._repository, this._ref) 
      : super(const AsyncValue.data(null));

  Future<bool> editSentence({
    required int id,
    required String originalText,
    required String translatedText,
    required String sourceLanguage,
    required String targetLanguage,
  }) async {
    state = const AsyncValue.loading(); // Pokaż spinner

    try {
      final dto = SentenceUpdate(
        originalText: originalText,
        translatedText: translatedText,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
      );

      // 1. Wywołanie API
      final updatedSentence = await _repository.updateSentence(id: id, data: dto);

      // 2. Aktualizacja lokalnego stanu listy (nie musimy odświeżać całej strony!)
      _ref.read(sentencesProvider.notifier).updateSentenceLocally(updatedSentence);

      // Edycja otwarta z trybu nauki: przerwana sesja od razu pokazuje poprawioną treść
      if (_ref.exists(sentenceStudyControllerProvider)) {
        _ref.read(sentenceStudyControllerProvider.notifier).applyEdit(updatedSentence);
      }

      if (_ref.exists(playerControllerProvider)) {
        _ref.read(playerControllerProvider.notifier).applyEdit(updatedSentence);
      }

      // ================= ZMIANA: Zabezpieczenie asynchroniczne =================
      if (!mounted) return false;
      // =======================================================================

      state = const AsyncValue.data(null); // Sukces
      return true;
    } catch (e, stack) {
      // ================= ZMIANA: PROFESJONALNA OBSŁUGA BŁĘDU =================
      final friendlyErrorMessage = ApiErrorHandler.getErrorMessage(e);

      // ================= ZMIANA: Zabezpieczenie asynchroniczne =================
      if (!mounted) return false;
      // =======================================================================

      state = AsyncValue.error(friendlyErrorMessage, stack);
      // =======================================================================
      return false;
    }
  }
}

// ================= ZMIANA: autoDispose =================
// Dodajemy .autoDispose, by zrzucić błędy po zamknięciu okna.
final editSentenceControllerProvider = 
    StateNotifierProvider.autoDispose<EditSentenceController, AsyncValue<void>>((ref) {
  final repo = ref.watch(sentencesRepositoryProvider);
  return EditSentenceController(repo, ref);
});
// =======================================================