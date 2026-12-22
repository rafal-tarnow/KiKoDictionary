import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../code_cards_routes.dart';
import '../../data/models/review.dart';
import '../../domain/review_intervals.dart';
import '../code_cards_ui.dart';
import '../controllers/decks_controller.dart';
import '../controllers/review_controller.dart';
import '../widgets/code_cards_status_views.dart';
import '../widgets/markdown_content.dart';

enum _StudyMenuAction { edit }

/// Tryb nauki (`/code/:deckId/study`): pytanie -> "Show answer" -> ocena.
///
/// Przyciski są na dole ekranu (zasięg kciuka). Na komputerze: Spacja / Enter odsłania
/// odpowiedź, klawisze 1-4 oceniają (Again / Hard / Good / Easy).
class ReviewView extends ConsumerWidget {
  final int deckId;

  const ReviewView({super.key, required this.deckId});

  ReviewController _controller(WidgetRef ref) => ref.read(reviewControllerProvider(deckId).notifier);

  Future<void> _rate(BuildContext context, WidgetRef ref, ReviewRating rating) async {
    HapticFeedback.lightImpact();
    final result = await _controller(ref).rate(rating);
    if (context.mounted) CodeCardsUi.showFailure(context, result);
  }

  KeyEventResult _onKey(BuildContext context, WidgetRef ref, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final state = ref.read(reviewControllerProvider(deckId));
    if (state.current == null) return KeyEventResult.ignored;

    final key = event.logicalKey;
    if (!state.isRevealed && (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.enter)) {
      _controller(ref).reveal();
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
        _rate(context, ref, ReviewRating.values[index]);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(reviewControllerProvider(deckId));
    final deck = ref.watch(decksControllerProvider.select((s) => s.findById(deckId)));
    final color = deck == null ? Colors.deepPurple : deck.displayColor;
    final total = state.reviewedCount + state.queue.length;

    return Focus(
      autofocus: true,
      onKeyEvent: (_, event) => _onKey(context, ref, event),
      child: Scaffold(
        backgroundColor: Colors.grey.shade50,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          leading: CloseButton(onPressed: () => CodeCardsRoutes.back(context, deckId: deckId)),
          titleSpacing: 0,
          title: Text(deck?.name ?? "Study", overflow: TextOverflow.ellipsis),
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
        body: _buildBody(context, ref, state, color),
      ),
    );
  }

  Widget _buildBody(BuildContext context, WidgetRef ref, ReviewState state, Color color) {
    final current = state.current;

    if (current == null && state.errorMessage != null) {
      return CodeCardsEmptyState(
        icon: Icons.cloud_off,
        title: "Could not load cards.",
        message: state.errorMessage!,
        action: FilledButton.icon(
          onPressed: _controller(ref).loadBatch,
          icon: const Icon(Icons.refresh),
          label: const Text("TRY AGAIN"),
        ),
      );
    }
    if (current == null && state.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (current == null) return _buildFinished(context, state);

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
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
                          text: current.card.isNew ? "NEW CARD" : "REVIEW",
                          color: current.card.isNew ? Colors.blue.shade700 : Colors.orange.shade800,
                        ),
                        const SizedBox(height: 12),
                        MarkdownContent(data: current.card.question, fontSize: 17),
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
                                    MarkdownContent(data: current.card.answer, fontSize: 16),
                                  ],
                                )
                              : const SizedBox(width: double.infinity),
                        ),
                      ],
                    ),
                  ),
                  // Menu karty w jej prawym górnym rogu (jak na liście kart), na wysokości napisu "REVIEW"
                  Positioned(top: 4, right: 4, child: _buildCardMenu(context, current, enabled: !state.isSubmitting)),
                ],
              ),
            ),
          ),
        ),
        _BottomActions(
          item: current,
          isRevealed: state.isRevealed,
          isSubmitting: state.isSubmitting,
          color: color,
          onReveal: _controller(ref).reveal,
          onRate: (rating) => _rate(context, ref, rating),
        ),
      ],
    );
  }

  Widget _buildCardMenu(BuildContext context, ReviewItem current, {required bool enabled}) {
    return PopupMenuButton<_StudyMenuAction>(
      tooltip: 'More actions',
      icon: const Icon(Icons.more_vert, color: Colors.grey),
      enabled: enabled,
      onSelected: (action) => switch (action) {
        _StudyMenuAction.edit => CodeCardsRoutes.openCardFromStudy(context, deckId, current.card.id),
      },
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: _StudyMenuAction.edit,
          child: Row(children: [Icon(Icons.edit, size: 20), SizedBox(width: 12), Text("Edit")]),
        ),
      ],
    );
  }

  Widget _buildFinished(BuildContext context, ReviewState state) {
    final reviewed = state.reviewedCount;
    return CodeCardsEmptyState(
      icon: reviewed == 0 ? Icons.event_available : Icons.celebration_outlined,
      title: reviewed == 0 ? "Nothing to study right now." : "Session complete!",
      message: reviewed == 0
          ? "All cards are scheduled for later. Come back then - or add new cards to this deck."
          : "You reviewed $reviewed ${reviewed == 1 ? 'card' : 'cards'}"
              "${state.againCount > 0 ? ' (${state.againCount}× again)' : ''}. "
              "Each card will come back right before you would forget it.",
      action: FilledButton.icon(
        onPressed: () => CodeCardsRoutes.back(context, deckId: deckId),
        icon: const Icon(Icons.arrow_back),
        label: const Text("BACK TO DECK"),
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
  final ReviewItem item;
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
    final color = CodeCardsUi.ratingColor(rating);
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
