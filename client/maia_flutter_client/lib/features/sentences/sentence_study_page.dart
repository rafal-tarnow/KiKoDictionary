import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/spaced_repetition/study_view.dart';
import '../../core/speech/speak_button.dart';
import '../player/presentation/add_to_player.dart';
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
      answerBuilder: (item) => Row(
        children: [
          Expanded(
            child: Text(
              item.sentence.englishText,
              style: const TextStyle(fontSize: 20, height: 1.4, fontWeight: FontWeight.w600),
            ),
          ),
          SpeakButton(text: item.sentence.englishText, language: item.sentence.englishTextLanguage),
        ],
      ),
      onReveal: controller.reveal,
      onRate: controller.rate,
      // Okno edycji otwiera się nad sesją, więc po zapisie widać to samo zdanie
      onEdit: (item) => showDialog<void>(
        context: context,
        builder: (context) => SentenceFormDialog(sentence: item.sentence),
      ),
      extraActions: [
        StudyMenuAction(
          icon: addToPlayerIcon,
          label: addToPlayerLabel,
          onSelected: (item) => addToPlayer(context, item.sentence),
        ),
      ],
      onRetry: controller.loadBatch,
      onClose: () => SentencesRoutes.closeStudy(context),
    );
  }
}
