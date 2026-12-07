import 'package:flutter/material.dart';
import '../../data/models/deck.dart';
import '../code_cards_ui.dart';

enum _DeckAction { edit, delete }

/// Kafelek talii na liście. Przeciąganie: uchwyt po lewej (mysz) lub długie
/// przytrzymanie całego kafelka (dotyk) - obsługuje `ReorderableListView`.
class DeckTile extends StatelessWidget {
  final Deck deck;
  final int index;
  final VoidCallback onOpen;
  final VoidCallback onStudy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const DeckTile({
    super.key,
    required this.deck,
    required this.index,
    required this.onOpen,
    required this.onStudy,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final color = deck.displayColor;

    return Card(
      elevation: 1,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: Colors.white,
      child: InkWell(
        onTap: onOpen,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 6, color: color),
              ReorderableDragStartListener(
                index: index,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Icons.drag_indicator, color: Colors.grey),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        deck.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
                      ),
                      if (deck.description != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          deck.description!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                        ),
                      ],
                      const SizedBox(height: 8),
                      DeckStatsRow(deck: deck),
                    ],
                  ),
                ),
              ),
              if (deck.toStudyCount > 0)
                Center(
                  child: IconButton(
                    tooltip: "Study now",
                    onPressed: onStudy,
                    icon: Icon(Icons.play_circle_fill, color: color, size: 32),
                  ),
                ),
              Center(
                child: PopupMenuButton<_DeckAction>(
                  tooltip: 'More actions',
                  icon: const Icon(Icons.more_vert, color: Colors.grey),
                  onSelected: (action) => switch (action) {
                    _DeckAction.edit => onEdit(),
                    _DeckAction.delete => onDelete(),
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: _DeckAction.edit,
                      child: ListTile(leading: Icon(Icons.edit), title: Text("Edit deck")),
                    ),
                    PopupMenuItem(
                      value: _DeckAction.delete,
                      child: ListTile(
                        leading: Icon(Icons.delete, color: Colors.red.shade400),
                        title: Text("Delete deck", style: TextStyle(color: Colors.red.shade700)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Liczniki talii: wszystkie karty, zaległe, nowe.
class DeckStatsRow extends StatelessWidget {
  final Deck deck;

  const DeckStatsRow({super.key, required this.deck});

  @override
  Widget build(BuildContext context) {
    if (deck.cardCount == 0) {
      return Text("No cards yet", style: TextStyle(fontSize: 12, color: Colors.grey.shade500));
    }
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        StatChip(label: "${deck.cardCount} ${deck.cardCount == 1 ? 'card' : 'cards'}", color: Colors.grey.shade700),
        if (deck.dueCount > 0) StatChip(label: "${deck.dueCount} due", color: Colors.orange.shade800),
        if (deck.newCount > 0) StatChip(label: "${deck.newCount} new", color: Colors.blue.shade700),
        if (deck.toStudyCount == 0) StatChip(label: "all caught up", color: Colors.green.shade700),
      ],
    );
  }
}

class StatChip extends StatelessWidget {
  final String label;
  final Color color;

  const StatChip({super.key, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
    );
  }
}
