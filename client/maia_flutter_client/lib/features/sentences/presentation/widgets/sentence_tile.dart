import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/spaced_repetition/review_status.dart';
import '../../../../core/speech/speak_button.dart';
import '../../../../core/widgets/blur_reveal.dart';
import '../../../player/presentation/add_to_player.dart';
import '../../data/sentence_model.dart';
import '../delete_sentence_controller.dart';
import '../sentences_provider.dart';
import 'sentence_form_dialog.dart';

enum _SentenceAction { edit, addToPlayer, moveToTop, moveToBottom, resetProgress, delete }

/// Kafelek zdania na liście "My Sentences".
///
/// Układ jak w Daily Tasks / Projects: uchwyt przeciągania po lewej, rzadziej używane
/// akcje w menu "⋮". Tekst po angielsku jest domyślnie rozmyty (tryb nauki).
/// Jak w Code Cards: stuknięcie w kafelek odkrywa go i ukrywa ponownie.
/// Przycisk z głośnikiem czyta tekst po angielsku, także rozmyty (nauka ze słuchu).
class SentenceTile extends ConsumerStatefulWidget {
  final Sentence sentence;

  /// Pozycja na bieżącej stronie - potrzebna uchwytowi przeciągania.
  final int index;
  final bool isFirstOverall;
  final bool isLastOverall;

  const SentenceTile({
    super.key,
    required this.sentence,
    required this.index,
    this.isFirstOverall = false,
    this.isLastOverall = false,
  });

  @override
  ConsumerState<SentenceTile> createState() => _SentenceTileState();
}

class _SentenceTileState extends ConsumerState<SentenceTile> {
  // Domyślnie ukryty - żeby przy nauce nie podglądać odpowiedzi
  bool _isEnglishRevealed = false;

  void _toggleEnglish() => setState(() => _isEnglishRevealed = !_isEnglishRevealed);

  void _onAction(_SentenceAction action) {
    switch (action) {
      case _SentenceAction.edit:
        showDialog(
          context: context,
          builder: (context) => SentenceFormDialog(sentence: widget.sentence),
        );
      case _SentenceAction.addToPlayer:
        addToPlayer(context, widget.sentence);
      case _SentenceAction.moveToTop:
        _move(toTop: true);
      case _SentenceAction.moveToBottom:
        _move(toTop: false);
      case _SentenceAction.resetProgress:
        _showResetConfirmation();
      case _SentenceAction.delete:
        _showDeleteConfirmation();
    }
  }

  Future<void> _move({required bool toTop}) async {
    // Pobieramy zależności przed await: po przeładowaniu strony ten kafelek może zniknąć
    // (kontener zamiast `ref`, bo `ref` zniszczonego kafelka nie wolno już używać)
    final container = ProviderScope.containerOf(context, listen: false);
    final notifier = container.read(sentencesProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final id = widget.sentence.id;

    final success = toTop ? await notifier.moveToTop(id) : await notifier.moveToBottom(id);
    final state = container.read(sentencesProvider);

    messenger.hideCurrentSnackBar();
    if (!success) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(state.errorMessage ?? "Failed to move the sentence."),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
          showCloseIcon: true,
        ),
      );
      return;
    }

    final targetPage = toTop ? 1 : state.totalPages;
    final isTargetVisible = state.currentPage == targetPage;
    messenger.showSnackBar(
      SnackBar(
        content: Text(toTop ? "Moved to the top of the list." : "Moved to the end of the list."),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
        // Flutter domyślnie NIE chowa komunikatu z przyciskiem akcji (persist = true) -
        // wymuszamy znikanie po czasie, a krzyżyk pozwala zamknąć go od razu
        persist: false,
        showCloseIcon: true,
        action: isTargetVisible
            ? null
            : SnackBarAction(
                label: "GO TO PAGE $targetPage",
                onPressed: () => notifier.loadSentences(page: targetPage),
              ),
      ),
    );
  }

  Future<void> _showResetConfirmation() async {
    // Jak w _move: po odświeżeniu listy ten kafelek może już nie istnieć
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Reset progress"),
        content: const Text("The sentence will become new again and its review history will be lost."),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text("CANCEL")),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text("RESET"),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final success = await container.read(sentencesProvider.notifier).resetProgress(widget.sentence.id);
    if (success) return;
    messenger.showSnackBar(
      const SnackBar(
        content: Text("Failed to reset the progress."),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showDeleteConfirmation() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Delete Sentence"),
        content: const Text("Are you sure you want to delete this sentence?"),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text("CANCEL")),
          TextButton(
            onPressed: () {
              // 1. Najpierw zamykamy dialog, 2. delegujemy operację do kontrolera
              Navigator.of(ctx).pop();
              ref
                  .read(deleteSentenceControllerProvider)
                  .deleteSentence(context: context, sentenceId: widget.sentence.id);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text("DELETE"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sentence = widget.sentence;
    final hideOriginal = sentence.hidesOriginalText && !_isEnglishRevealed;
    final hideTranslation = !sentence.hidesOriginalText && !_isEnglishRevealed;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      elevation: 2,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _toggleEnglish,
        child: Padding(
          padding: const EdgeInsets.all(4.0),
          child: ConstrainedBox(
            // Zawsze jest miejsce na menu i głośnik jedno pod drugim
            constraints: const BoxConstraints(minHeight: 2 * _actionSize),
            child: Stack(
              children: [
                _buildContentRow(sentence, hideOriginal, hideTranslation),
                // Kolumna akcji nałożona na zarezerwowane miejsce po prawej - zna wysokość kafelka,
                // więc może ustawić głośnik na środku (patrz _buildActions)
                Positioned(top: 0, bottom: 0, right: 0, width: _actionSize, child: _buildActions()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContentRow(Sentence sentence, bool hideOriginal, bool hideTranslation) {
    return Row(
      // Uchwyt wyśrodkowany w pionie względem całego kafelka
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // --- Uchwyt przeciągania: zawsze po lewej (jak w Daily Tasks i Projects) ---
        // Wąski (mały poziomy margines), żeby zostawić jak najwięcej miejsca na tekst
        ReorderableDragStartListener(
          index: widget.index,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 2, vertical: 10),
            child: Icon(Icons.drag_indicator, color: Colors.grey),
          ),
        ),

        // --- Treść ---
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 0, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _HideableText(
                  text: sentence.originalText,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  isHidden: hideOriginal,
                  onReveal: _toggleEnglish,
                ),
                const SizedBox(height: 4),
                _HideableText(
                  text: sentence.translatedText,
                  style: const TextStyle(fontStyle: FontStyle.italic, color: Colors.black87),
                  isHidden: hideTranslation,
                  onReveal: _toggleEnglish,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (sentence.canBeStudied) ...[
                      Flexible(child: ReviewStatusChips(dueAt: sentence.dueAt, lapses: sentence.lapses)),
                      const SizedBox(width: 10),
                    ],
                    Icon(Icons.language, size: 14, color: Colors.grey[600]),
                    const SizedBox(width: 4),
                    Text(
                      '${sentence.sourceLanguage}:${sentence.targetLanguage}',
                      style: TextStyle(color: Colors.grey[600], fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        // Miejsce na kolumnę akcji (menu + głośnik), nakładaną w build()
        const SizedBox(width: _actionSize),
      ],
    );
  }

  /// Menu w prawym górnym rogu, głośnik na środku wysokości kafelka.
  /// Przy niskim kafelku głośnik nie wchodzi na menu - staje tuż pod nim.
  Widget _buildActions() {
    final sentence = widget.sentence;
    return LayoutBuilder(
      builder: (context, constraints) {
        final centeredTop = (constraints.maxHeight - _actionSize) / 2;
        final speakTop = centeredTop < _actionSize ? _actionSize : centeredTop;
        return Stack(
          children: [
            Positioned(top: 0, left: 0, right: 0, child: _buildMenu()),
            if (sentence.hasEnglishText)
              Positioned(
                top: speakTop,
                left: 0,
                right: 0,
                child: SpeakButton(
                  text: sentence.englishText,
                  language: sentence.englishTextLanguage,
                  style: _compactIconStyle,
                  iconSize: _compactIconSize,
                ),
              ),
          ],
        );
      },
    );
  }

  // Kompaktowe przyciski (36 px zamiast domyślnych 48) - więcej miejsca na tekst na wąskich ekranach
  static const double _actionSize = 36;
  static const double _compactIconSize = 20;
  static final ButtonStyle _compactIconStyle = IconButton.styleFrom(
    fixedSize: const Size.square(_actionSize),
    minimumSize: const Size.square(_actionSize),
    padding: EdgeInsets.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  // --- Rzadziej używane akcje ---
  Widget _buildMenu() {
    return PopupMenuButton<_SentenceAction>(
      tooltip: 'More actions',
      style: _compactIconStyle,
      iconSize: _compactIconSize,
      padding: EdgeInsets.zero,
      icon: const Icon(Icons.more_vert, color: Colors.grey),
      onSelected: _onAction,
      itemBuilder: (context) => [
        const PopupMenuItem(
          value: _SentenceAction.edit,
          child: _MenuRow(icon: Icons.edit, label: "Edit"),
        ),
        if (widget.sentence.hasEnglishText)
          const PopupMenuItem(
            value: _SentenceAction.addToPlayer,
            child: _MenuRow(icon: addToPlayerIcon, label: addToPlayerLabel),
          ),
        PopupMenuItem(
          value: _SentenceAction.moveToTop,
          enabled: !widget.isFirstOverall,
          child: const _MenuRow(icon: Icons.vertical_align_top, label: "Move to top"),
        ),
        PopupMenuItem(
          value: _SentenceAction.moveToBottom,
          enabled: !widget.isLastOverall,
          child: const _MenuRow(icon: Icons.vertical_align_bottom, label: "Move to end"),
        ),
        if (!widget.sentence.isNew)
          const PopupMenuItem(
            value: _SentenceAction.resetProgress,
            child: _MenuRow(icon: Icons.restart_alt, label: "Reset progress"),
          ),
        PopupMenuItem(
          value: _SentenceAction.delete,
          child: _MenuRow(icon: Icons.delete, label: "Delete", color: Colors.red.shade700),
        ),
      ],
    );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;

  const _MenuRow({required this.icon, required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 12),
        Text(label, style: color == null ? null : TextStyle(color: color)),
      ],
    );
  }
}

/// Tekst, który można rozmyć (tryb nauki). Rozmyty tekst nie jest czytany przez
/// czytniki ekranu (inaczej "podpowiadałby" odpowiedź) i odkrywa się po dotknięciu.
class _HideableText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final bool isHidden;
  final VoidCallback onReveal;

  const _HideableText({required this.text, required this.style, required this.isHidden, required this.onReveal});

  @override
  Widget build(BuildContext context) {
    return BlurReveal(isHidden: isHidden, onReveal: onReveal, child: Text(text, style: style));
  }
}
