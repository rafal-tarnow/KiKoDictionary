import 'package:flutter/material.dart';
import '../../../../core/widgets/blur_reveal.dart';
import '../../data/models/code_card.dart';
import '../../domain/review_intervals.dart';
import 'deck_tile.dart';
import 'markdown_content.dart';

enum CodeCardAction { edit, moveToTop, moveToBottom, resetProgress, delete }

/// Kafelek fiszki na liście talii: pytanie (Markdown) i rozmyta odpowiedź (tryb nauki).
///
/// Układ jak w My Sentences: uchwyt przeciągania po lewej, akcje w menu "⋮".
/// Stuknięcie w kafelek przełącza rozmycie odpowiedzi (odkryj / ukryj ponownie).
/// Edycja jest dostępna tylko z menu "⋮" - żeby nauka nie otwierała edytora przypadkiem.
class CodeCardTile extends StatefulWidget {
  final CodeCard card;
  final int index;
  final bool hideAnswer;
  final ValueChanged<CodeCardAction> onAction;

  const CodeCardTile({
    super.key,
    required this.card,
    required this.index,
    required this.hideAnswer,
    required this.onAction,
  });

  @override
  State<CodeCardTile> createState() => _CodeCardTileState();
}

class _CodeCardTileState extends State<CodeCardTile> {
  /// Lokalne odwrócenie globalnego przełącznika "pokaż / ukryj odpowiedzi" dla tej karty.
  bool _toggled = false;

  @override
  void didUpdateWidget(CodeCardTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Globalny przełącznik "pokaż / ukryj odpowiedzi" zeruje lokalne odkrycie
    if (oldWidget.hideAnswer != widget.hideAnswer) _toggled = false;
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final isHidden = widget.hideAnswer != _toggled;

    return Card(
      elevation: 1,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: Colors.white,
      child: InkWell(
        onTap: _toggleAnswer,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ReorderableDragStartListener(
              index: widget.index,
              child: const Padding(
                padding: EdgeInsets.fromLTRB(6, 14, 2, 14),
                child: Icon(Icons.drag_indicator, color: Colors.grey),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 0, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MarkdownContent(data: card.question, fontSize: 15),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Divider(height: 1),
                    ),
                    BlurReveal(
                      isHidden: isHidden,
                      onReveal: _toggleAnswer,
                      semanticLabel: "Hidden answer. Tap to reveal.",
                      child: MarkdownContent(data: card.answer, fontSize: 14),
                    ),
                    const SizedBox(height: 10),
                    _ReviewStatus(card: card),
                  ],
                ),
              ),
            ),
            PopupMenuButton<CodeCardAction>(
              tooltip: 'More actions',
              icon: const Icon(Icons.more_vert, color: Colors.grey),
              onSelected: widget.onAction,
              itemBuilder: (context) => [
                _menuItem(CodeCardAction.edit, Icons.edit, "Edit"),
                _menuItem(CodeCardAction.moveToTop, Icons.vertical_align_top, "Move to top"),
                _menuItem(CodeCardAction.moveToBottom, Icons.vertical_align_bottom, "Move to end"),
                if (!card.isNew) _menuItem(CodeCardAction.resetProgress, Icons.restart_alt, "Reset progress"),
                _menuItem(CodeCardAction.delete, Icons.delete, "Delete", color: Colors.red.shade700),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _toggleAnswer() => setState(() => _toggled = !_toggled);

  PopupMenuItem<CodeCardAction> _menuItem(CodeCardAction value, IconData icon, String label, {Color? color}) {
    return PopupMenuItem(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 12),
          Text(label, style: color == null ? null : TextStyle(color: color)),
        ],
      ),
    );
  }
}

/// "New" / "Due" / "in 6d" + ile razy karta została zapomniana.
class _ReviewStatus extends StatelessWidget {
  final CodeCard card;

  const _ReviewStatus({required this.card});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final Color color;
    if (card.isNew) {
      color = Colors.blue.shade700;
    } else if (card.isDue(now)) {
      color = Colors.orange.shade800;
    } else {
      color = Colors.grey.shade600;
    }

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        StatChip(label: describeDue(card.dueAt, now: now), color: color),
        if (card.lapses > 0)
          StatChip(label: "forgotten ${card.lapses}×", color: Colors.red.shade400),
      ],
    );
  }
}
