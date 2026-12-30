import 'package:flutter/material.dart';
import '../../../sentences/data/sentence_model.dart';

/// Zdanie na liście Playera. Stuknięcie: graj od tego zdania, a na grającym - pauza.
class PlayerTile extends StatelessWidget {
  final Sentence sentence;

  /// Pozycja na liście - potrzebna uchwytowi przeciągania.
  final int index;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  const PlayerTile({
    super.key,
    required this.sentence,
    required this.index,
    required this.isCurrent,
    required this.isPlaying,
    required this.onTap,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      elevation: isCurrent ? 3 : 1,
      color: isCurrent ? Colors.deepPurple.shade50 : Colors.white,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
          child: Row(
            children: [
              ReorderableDragStartListener(
                index: index,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 2, vertical: 10),
                  child: Icon(Icons.drag_indicator, color: Colors.grey),
                ),
              ),
              SizedBox(
                width: 28,
                child: Icon(
                  isPlaying ? Icons.volume_up : Icons.play_arrow,
                  size: 20,
                  color: isCurrent ? Colors.deepPurple : Colors.grey.shade400,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sentence.englishText,
                        style: TextStyle(fontSize: 15, fontWeight: isCurrent ? FontWeight.bold : FontWeight.w500),
                      ),
                      const SizedBox(height: 2),
                      Text(sentence.promptText, style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: "Remove from player",
                onPressed: onRemove,
                icon: Icon(Icons.playlist_remove, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
