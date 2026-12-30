import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../widgets/empty_state.dart';
import 'review_intervals.dart';
import 'review_models.dart';
import 'review_session.dart';
import 'review_status.dart';

/// Pozycja menu "⋮" na karcie.
class StudyMenuAction<T> {
  final IconData icon;
  final String label;
  final ValueChanged<T> onSelected;

  const StudyMenuAction({required this.icon, required this.label, required this.onSelected});
}

/// Ekran nauki wspólny dla Code Cards i My Sentences: pytanie -> "Show answer" -> ocena.
///
/// Przyciski są na dole ekranu (zasięg kciuka). Na komputerze: Spacja / Enter odsłania
/// odpowiedź, klawisze 1-4 oceniają (Again / Hard / Good / Easy).
class StudyView<T extends ReviewEntry> extends StatelessWidget {
  final String title;
  final Color color;
  final ReviewSessionState<T> state;

  /// Nazwa elementu do napisów: "card" / "cards".
  final String itemName;
  final String itemNamePlural;

  /// Dokąd wraca przycisk po zakończonej sesji, np. "BACK TO DECK".
  final String backLabel;
  final Widget Function(T item) questionBuilder;
  final Widget Function(T item) answerBuilder;
  final VoidCallback onReveal;

  /// Zwraca komunikat błędu albo `null`, gdy ocena się zapisała.
  final Future<String?> Function(ReviewRating rating) onRate;
  final ValueChanged<T> onEdit;

  /// Dodatkowe pozycje menu "⋮" pod "Edit".
  final List<StudyMenuAction<T>> extraActions;
  final VoidCallback onRetry;
  final VoidCallback onClose;

  const StudyView({
    super.key,
    required this.title,
    required this.color,
    required this.state,
    required this.itemName,
    required this.itemNamePlural,
    required this.backLabel,
    required this.questionBuilder,
    required this.answerBuilder,
    required this.onReveal,
    required this.onRate,
    required this.onEdit,
    this.extraActions = const [],
    required this.onRetry,
    required this.onClose,
  });

  Future<void> _rate(BuildContext context, ReviewRating rating) async {
    HapticFeedback.lightImpact();
    final error = await onRate(rating);
    if (error == null || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error), backgroundColor: Colors.red, behavior: SnackBarBehavior.floating),
    );
  }

  KeyEventResult _onKey(BuildContext context, KeyEvent event) {
    if (event is! KeyDownEvent || state.current == null) return KeyEventResult.ignored;

    final key = event.logicalKey;
    if (!state.isRevealed && (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.enter)) {
      onReveal();
      return KeyEventResult.handled;
    }
    if (state.isRevealed) {
      const keys = [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
      ];
      final index = keys.indexOf(key);
      if (index != -1) {
        _rate(context, ReviewRating.values[index]);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final total = state.totalCount;
    final current = state.current;

    return Focus(
      autofocus: true,
      onKeyEvent: (_, event) => _onKey(context, event),
      child: Scaffold(
        backgroundColor: Colors.grey.shade50,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          leading: CloseButton(onPressed: onClose),
          titleSpacing: 0,
          title: Text(title, overflow: TextOverflow.ellipsis),
          actions: [
            if (total > 0)
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Text(
                    "${state.reviewedCount} / $total",
                    style: TextStyle(fontWeight: FontWeight.w600, color: Colors.grey.shade700),
                  ),
                ),
              ),
          ],
          bottom: total == 0
              ? null
              : PreferredSize(
                  preferredSize: const Size.fromHeight(4),
                  child: LinearProgressIndicator(
                    value: state.reviewedCount / total,
                    minHeight: 4,
                    color: color,
                    backgroundColor: color.withValues(alpha: 0.15),
                  ),
                ),
        ),
        body: _buildBody(current),
        // Jako dolny pasek Scaffoldu: komunikaty pokazują się NAD przyciskami ocen, a nie na nich
        bottomNavigationBar: current == null
            ? null
            : _BottomActions(
                item: current,
                isRevealed: state.isRevealed,
                isSubmitting: state.isSubmitting,
                color: color,
                onReveal: onReveal,
                onRate: (rating) => _rate(context, rating),
              ),
      ),
    );
  }

  Widget _buildBody(T? current) {
    if (current != null) return _buildItem(current);
    if (state.errorMessage != null) {
      return EmptyState(
        icon: Icons.cloud_off,
        title: "Could not load $itemNamePlural.",
        message: state.errorMessage!,
        action: FilledButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh),
          label: const Text("TRY AGAIN"),
        ),
      );
    }
    if (state.isLoading) return const Center(child: CircularProgressIndicator());
    return _buildFinished();
  }

  Widget _buildItem(T item) {
    return SingleChildScrollView(
      // Następny element zaczyna się od góry, nawet gdy poprzedni był przewinięty
      key: ValueKey((item.id, state.reviewedCount)),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Card(
        elevation: 1,
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SectionLabel(
                    text: item.isNew ? "NEW ${itemName.toUpperCase()}" : "REVIEW",
                    color: item.isNew ? ReviewColors.isNew : ReviewColors.due,
                  ),
                  const SizedBox(height: 12),
                  questionBuilder(item),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 200),
                    alignment: Alignment.topCenter,
                    child: state.isRevealed
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 16),
                                child: Divider(height: 1),
                              ),
                              _SectionLabel(text: "ANSWER", color: color),
                              const SizedBox(height: 12),
                              answerBuilder(item),
                            ],
                          )
                        : const SizedBox(width: double.infinity),
                  ),
                ],
              ),
            ),
            // Menu w prawym górnym rogu karty (jak na liście), na wysokości napisu "REVIEW"
            Positioned(top: 4, right: 4, child: _buildMenu(item)),
          ],
        ),
      ),
    );
  }

  Widget _buildMenu(T item) {
    return PopupMenuButton<StudyMenuAction<T>>(
      tooltip: 'More actions',
      icon: const Icon(Icons.more_vert, color: Colors.grey),
      enabled: !state.isSubmitting,
      onSelected: (action) => action.onSelected(item),
      itemBuilder: (context) => [
        for (final action in [
          StudyMenuAction<T>(icon: Icons.edit, label: "Edit", onSelected: onEdit),
          ...extraActions,
        ])
          PopupMenuItem(
            value: action,
            child: Row(children: [Icon(action.icon, size: 20), const SizedBox(width: 12), Text(action.label)]),
          ),
      ],
    );
  }

  Widget _buildFinished() {
    final reviewed = state.reviewedCount;
    return EmptyState(
      icon: reviewed == 0 ? Icons.event_available : Icons.celebration_outlined,
      title: reviewed == 0 ? "Nothing to study right now." : "Session complete!",
      message: reviewed == 0
          ? "All $itemNamePlural are scheduled for later. Come back then - or add new ones."
          : "You reviewed $reviewed ${reviewed == 1 ? itemName : itemNamePlural}"
              "${state.againCount > 0 ? ' (${state.againCount}× again)' : ''}. "
              "Each $itemName will come back right before you would forget it.",
      action: FilledButton.icon(
        onPressed: onClose,
        icon: const Icon(Icons.arrow_back),
        label: Text(backLabel),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  final Color color;

  const _SectionLabel({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: color),
    );
  }
}

/// Dół ekranu: "Show answer" albo cztery oceny z podpisem, kiedy karta wróci.
class _BottomActions extends StatelessWidget {
  final ReviewEntry item;
  final bool isRevealed;
  final bool isSubmitting;
  final Color color;
  final VoidCallback onReveal;
  final ValueChanged<ReviewRating> onRate;

  const _BottomActions({
    required this.item,
    required this.isRevealed,
    required this.isSubmitting,
    required this.color,
    required this.onReveal,
    required this.onRate,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: isRevealed
              ? Row(
                  children: [
                    for (final rating in ReviewRating.values)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: _RatingButton(
                            rating: rating,
                            interval: item.nextIntervals[rating],
                            onPressed: isSubmitting ? null : () => onRate(rating),
                          ),
                        ),
                      ),
                  ],
                )
              : SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: FilledButton(
                    onPressed: onReveal,
                    style: FilledButton.styleFrom(
                      backgroundColor: color,
                      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                    ),
                    child: const Text("SHOW ANSWER"),
                  ),
                ),
        ),
      ),
    );
  }
}

class _RatingButton extends StatelessWidget {
  final ReviewRating rating;
  final Duration? interval;
  final VoidCallback? onPressed;

  const _RatingButton({required this.rating, required this.interval, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final color = _ratingColor(rating);
    final when = interval == null ? '' : formatReviewInterval(interval!);

    return Semantics(
      button: true,
      label: "${rating.label}${when.isEmpty ? '' : ', next review in $when'}",
      child: ExcludeSemantics(
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor: color,
            side: BorderSide(color: color.withValues(alpha: 0.6)),
            backgroundColor: color.withValues(alpha: 0.06),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            minimumSize: const Size(0, 56),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(rating.label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              if (when.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(when, style: TextStyle(fontSize: 12, color: color.withValues(alpha: 0.85))),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Color _ratingColor(ReviewRating rating) {
  return switch (rating) {
    ReviewRating.again => Colors.red.shade600,
    ReviewRating.hard => Colors.orange.shade800,
    ReviewRating.good => Colors.green.shade700,
    ReviewRating.easy => Colors.blue.shade700,
  };
}
