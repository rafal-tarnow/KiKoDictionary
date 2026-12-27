import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/spaced_repetition/study_view.dart';
import '../../code_cards_routes.dart';
import '../../data/models/review.dart';
import '../code_cards_ui.dart';
import '../controllers/decks_controller.dart';
import '../controllers/review_controller.dart';
import '../widgets/markdown_content.dart';

/// Tryb nauki talii (`/code/:deckId/study`). Wygląd i obsługa: wspólny [StudyView].
class ReviewView extends ConsumerWidget {
  final int deckId;

  const ReviewView({super.key, required this.deckId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(reviewControllerProvider(deckId).notifier);
    final deck = ref.watch(decksControllerProvider.select((s) => s.findById(deckId)));

    return StudyView<ReviewItem>(
      title: deck?.name ?? "Study",
      color: deck == null ? Colors.deepPurple : deck.displayColor,
      state: ref.watch(reviewControllerProvider(deckId)),
      itemName: "card",
      itemNamePlural: "cards",
      backLabel: "BACK TO DECK",
      questionBuilder: (item) => MarkdownContent(data: item.card.question, fontSize: 17),
      answerBuilder: (item) => MarkdownContent(data: item.card.answer, fontSize: 16),
      onReveal: controller.reveal,
      onRate: controller.rate,
      onEdit: (item) => CodeCardsRoutes.openCardFromStudy(context, deckId, item.card.id),
      onRetry: controller.loadBatch,
      onClose: () => CodeCardsRoutes.back(context, deckId: deckId),
    );
  }
}
