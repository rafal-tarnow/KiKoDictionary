import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/spaced_repetition/study_view.dart';
import 'data/sentence_review_models.dart';
import 'presentation/sentence_study_controller.dart';
import 'presentation/widgets/sentence_form_dialog.dart';
import 'sentences_routes.dart';

/// Tryb nauki zdań (`/sentences/study`). Wygląd i obsługa: wspólny z Code Cards [StudyView].
/// Pytaniem jest tekst w języku ojczystym, odpowiedzią - angielski (rozmyty na liście).
class SentenceStudyPage extends ConsumerWidget {
  const SentenceStudyPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(sentenceStudyControllerProvider.notifier);

    return StudyView<SentenceReviewItem>(
      title: "Sentences",
      color: Colors.deepPurple,
      state: ref.watch(sentenceStudyControllerProvider),
      itemName: "sentence",
      itemNamePlural: "sentences",
      backLabel: "BACK TO SENTENCES",
      questionBuilder: (item) => Text(item.sentence.promptText, style: const TextStyle(fontSize: 20, height: 1.4)),
      answerBuilder: (item) => Text(
        item.sentence.englishText,
        style: const TextStyle(fontSize: 20, height: 1.4, fontWeight: FontWeight.w600),
      ),
      onReveal: controller.reveal,
      onRate: controller.rate,
      // Okno edycji otwiera się nad sesją, więc po zapisie widać to samo zdanie
      onEdit: (item) => showDialog<void>(
        context: context,
        builder: (context) => SentenceFormDialog(sentence: item.sentence),
      ),
      onRetry: controller.loadBatch,
      onClose: () => SentencesRoutes.closeStudy(context),
    );
  }
}
