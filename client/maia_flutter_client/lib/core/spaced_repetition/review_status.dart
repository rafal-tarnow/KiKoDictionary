import 'package:flutter/material.dart';
import '../widgets/stat_chip.dart';
import 'review_intervals.dart';

/// Kolory stanów nauki - te same na listach, w licznikach i w sesji.
abstract final class ReviewColors {
  static final Color isNew = Colors.blue.shade700;
  static final Color due = Colors.orange.shade800;
}

/// "New" / "Due" / "in 6d" + ile razy element został zapomniany.
class ReviewStatusChips extends StatelessWidget {
  final DateTime? dueAt;
  final int lapses;

  const ReviewStatusChips({super.key, required this.dueAt, required this.lapses});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final due = dueAt;
    final Color color;
    if (due == null) {
      color = ReviewColors.isNew;
    } else if (!due.isAfter(now)) {
      color = ReviewColors.due;
    } else {
      color = Colors.grey.shade600;
    }

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        StatChip(label: describeDue(due, now: now), color: color),
        if (lapses > 0) StatChip(label: "forgotten $lapses×", color: Colors.red.shade400),
      ],
    );
  }
}

/// Liczniki: wszystkie, zaległe, nowe, np. "85 sentences", "3 due", "20 new".
class ReviewStatsRow extends StatelessWidget {
  final String totalLabel;
  final int dueCount;
  final int newCount;

  const ReviewStatsRow({super.key, required this.totalLabel, required this.dueCount, required this.newCount});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        StatChip(label: totalLabel, color: Colors.grey.shade700),
        if (dueCount > 0) StatChip(label: "$dueCount due", color: ReviewColors.due),
        if (newCount > 0) StatChip(label: "$newCount new", color: ReviewColors.isNew),
        if (dueCount + newCount == 0) StatChip(label: "all caught up", color: Colors.green.shade700),
      ],
    );
  }
}

/// Ramka nad listą: opis, liczniki i "STUDY NOW" (albo kiedy najbliższa powtórka).
class StudyPanel extends StatelessWidget {
  final Color color;
  final String? description;
  final Widget stats;

  /// `false` = pusta lista, nie ma czego się uczyć.
  final bool hasItems;

  /// Ile czeka na naukę teraz, z podpisem (np. "3 cards"); `null` = nic nie czeka.
  final String? toStudyLabel;
  final DateTime? nextDueAt;
  final VoidCallback onStudy;

  /// Dopasowanie do marginesów kafelków listy pod spodem.
  final EdgeInsets margin;

  const StudyPanel({
    super.key,
    required this.color,
    this.description,
    required this.stats,
    this.hasItems = true,
    required this.toStudyLabel,
    required this.nextDueAt,
    required this.onStudy,
    this.margin = const EdgeInsets.fromLTRB(12, 12, 12, 6),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: margin,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (description != null) ...[
            Text(description!, style: TextStyle(color: Colors.grey.shade800, height: 1.4)),
            const SizedBox(height: 10),
          ],
          stats,
          if (hasItems) ...[
            const SizedBox(height: 12),
            toStudyLabel == null ? _buildCaughtUp() : _buildStudyButton(toStudyLabel!),
          ],
        ],
      ),
    );
  }

  Widget _buildStudyButton(String label) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: onStudy,
        style: FilledButton.styleFrom(
          backgroundColor: color,
          padding: const EdgeInsets.symmetric(vertical: 14),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        icon: const Icon(Icons.play_arrow_rounded),
        label: Text("STUDY NOW · $label"),
      ),
    );
  }

  Widget _buildCaughtUp() {
    return Row(
      children: [
        Icon(Icons.check_circle, color: Colors.green.shade600, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            nextDueAt == null ? "All caught up!" : "All caught up! Next review ${describeDue(nextDueAt)}.",
            style: TextStyle(color: Colors.grey.shade800, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
