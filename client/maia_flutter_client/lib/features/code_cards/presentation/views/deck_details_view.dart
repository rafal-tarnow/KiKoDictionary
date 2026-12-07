import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/widgets/app_scaffold.dart';
import '../../code_cards_routes.dart';
import '../../data/models/code_card.dart';
import '../../data/models/deck.dart';
import '../../domain/action_result.dart';
import '../../domain/review_intervals.dart';
import '../code_cards_ui.dart';
import '../controllers/deck_cards_controller.dart';
import '../controllers/decks_controller.dart';
import '../deck_actions.dart';
import '../widgets/code_card_tile.dart';
import '../widgets/code_cards_status_views.dart';
import '../widgets/deck_tile.dart';

enum _DeckMenuAction { edit, delete }

/// Poziom 2 (`/code/:deckId`): karty talii (przeciągalne), przycisk nauki i statystyki.
class DeckDetailsView extends ConsumerStatefulWidget {
  final int deckId;

  const DeckDetailsView({super.key, required this.deckId});

  @override
  ConsumerState<DeckDetailsView> createState() => _DeckDetailsViewState();
}

class _DeckDetailsViewState extends ConsumerState<DeckDetailsView> {
  /// Odpowiedzi domyślnie rozmyte - lista kart też służy do szybkiej nauki.
  bool _hideAnswers = true;

  int get _deckId => widget.deckId;

  DeckCardsController get _controller => ref.read(deckCardsControllerProvider(_deckId).notifier);

  Future<void> _onCardAction(CodeCard card, CodeCardAction action) async {
    final ActionResult result;
    switch (action) {
      case CodeCardAction.edit:
        CodeCardsRoutes.openCard(context, _deckId, card.id);
        return;
      case CodeCardAction.moveToTop:
        result = await _controller.moveToTop(card.id);
      case CodeCardAction.moveToBottom:
        result = await _controller.moveToBottom(card.id);
      case CodeCardAction.resetProgress:
        final confirmed = await showCodeCardsConfirmDialog(
          context,
          title: "Reset progress",
          message: "The card will become new again and its review history will be lost.",
          confirmLabel: "RESET",
        );
        if (!confirmed) return;
        result = await _controller.resetProgress(card.id);
      case CodeCardAction.delete:
        final confirmed = await showCodeCardsConfirmDialog(
          context,
          title: "Delete Card",
          message: "Are you sure you want to delete this card?",
        );
        if (!confirmed) return;
        result = await _controller.deleteCard(card.id);
    }
    if (mounted) CodeCardsUi.showFailure(context, result);
  }

  @override
  Widget build(BuildContext context) {
    final deck = ref.watch(decksControllerProvider.select((s) => s.findById(_deckId)));
    final decksReady = ref.watch(decksControllerProvider.select((s) => !s.isLoading && s.errorMessage == null));

    // Lista talii załadowana, a takiej talii nie ma (usunięta / obca / zły link)
    if (deck == null && decksReady) return _buildNotFound(context);

    final state = ref.watch(deckCardsControllerProvider(_deckId));

    return AppScaffold(
      title: deck?.name ?? "Deck",
      titleSpacing: 0,
      titleWidget: Row(
        children: [
          if (deck != null) ...[
            Icon(Icons.style, color: deck.displayColor),
            const SizedBox(width: 8),
          ],
          Expanded(child: Text(deck?.name ?? "Deck", overflow: TextOverflow.ellipsis)),
        ],
      ),
      leading: BackButton(onPressed: () => CodeCardsRoutes.back(context)),
      actions: [
        IconButton(
          tooltip: _hideAnswers ? "Show answers" : "Hide answers",
          onPressed: () => setState(() => _hideAnswers = !_hideAnswers),
          icon: Icon(_hideAnswers ? Icons.visibility_outlined : Icons.visibility_off_outlined),
        ),
        CodeCardsRefreshButton(isLoading: state.isLoading, onPressed: _controller.loadCards),
        if (deck != null)
          PopupMenuButton<_DeckMenuAction>(
            tooltip: 'More actions',
            onSelected: (action) => switch (action) {
              _DeckMenuAction.edit => DeckActions.edit(context, ref, deck),
              _DeckMenuAction.delete => DeckActions.delete(
                  context,
                  ref,
                  deck,
                  onConfirmed: () => context.goNamed(CodeCardsRoutes.list),
                ),
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: _DeckMenuAction.edit,
                child: ListTile(leading: Icon(Icons.edit), title: Text("Edit deck")),
              ),
              PopupMenuItem(
                value: _DeckMenuAction.delete,
                child: ListTile(
                  leading: Icon(Icons.delete, color: Colors.red.shade400),
                  title: Text("Delete deck", style: TextStyle(color: Colors.red.shade700)),
                ),
              ),
            ],
          ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'code_deck_fab',
        onPressed: () => CodeCardsRoutes.openNewCard(context, _deckId),
        icon: const Icon(Icons.add),
        label: const Text("NEW CARD"),
      ),
      body: Column(
        children: [
          if (state.errorMessage != null)
            CodeCardsErrorBanner(message: state.errorMessage!, onRetry: _controller.loadCards),
          if (state.isLoading && state.cards.isNotEmpty) const LinearProgressIndicator(minHeight: 3),
          Expanded(child: _buildBody(context, state, deck)),
        ],
      ),
    );
  }

  Widget _buildNotFound(BuildContext context) {
    return AppScaffold(
      title: "Deck",
      leading: BackButton(onPressed: () => context.goNamed(CodeCardsRoutes.list)),
      body: CodeCardsEmptyState(
        icon: Icons.layers_clear_outlined,
        title: "Deck not found.",
        message: "It may have been deleted or the link is no longer valid.",
        action: FilledButton.icon(
          onPressed: () => context.goNamed(CodeCardsRoutes.list),
          icon: const Icon(Icons.library_books_outlined),
          label: const Text("BACK TO DECKS"),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, DeckCardsState state, Deck? deck) {
    if (state.isLoading && state.cards.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    final header = deck == null ? null : _DeckHeader(deck: deck, cards: state.cards);
    if (state.cards.isEmpty) {
      return Column(
        children: [
          ?header,
          Expanded(
            child: CodeCardsEmptyState(
              icon: Icons.post_add,
              title: "This deck has no cards yet.",
              message: "Add a question and an answer - code blocks with syntax highlighting are supported.",
              action: FilledButton.icon(
                onPressed: () => CodeCardsRoutes.openNewCard(context, _deckId),
                icon: const Icon(Icons.add),
                label: const Text("ADD FIRST CARD"),
              ),
            ),
          ),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: _controller.loadCards,
      child: ReorderableListView.builder(
        header: header,
        padding: const EdgeInsets.only(bottom: 88), // odstęp na FAB
        itemCount: state.cards.length,
        buildDefaultDragHandles: false,
        proxyDecorator: codeCardsDragProxyDecorator,
        onReorderItem: (oldIndex, newIndex) async {
          final result = await _controller.reorderCards(oldIndex, newIndex);
          if (context.mounted) CodeCardsUi.showFailure(context, result);
        },
        itemBuilder: (context, index) {
          final card = state.cards[index];
          return ReorderableDelayedDragStartListener(
            key: ValueKey(card.id),
            index: index,
            child: CodeCardTile(
              card: card,
              index: index,
              hideAnswer: _hideAnswers,
              onOpen: () => CodeCardsRoutes.openCard(context, _deckId, card.id),
              onAction: (action) => _onCardAction(card, action),
            ),
          );
        },
      ),
    );
  }
}

/// Opis talii, liczniki i główny przycisk "Study now".
/// Liczniki pochodzą z aktualnej listy kart (źródło prawdy w tym widoku).
class _DeckHeader extends StatelessWidget {
  final Deck deck;
  final List<CodeCard> cards;

  const _DeckHeader({required this.deck, required this.cards});

  @override
  Widget build(BuildContext context) {
    final color = deck.displayColor;
    final now = DateTime.now();
    final due = cards.where((card) => card.isDue(now)).length;
    final fresh = cards.where((card) => card.isNew).length;
    final toStudy = due + fresh;
    final stats = deck.copyWith(cardCount: cards.length, dueCount: due, newCount: fresh);

    DateTime? nextDue;
    for (final card in cards) {
      final dueAt = card.dueAt;
      if (dueAt != null && dueAt.isAfter(now) && (nextDue == null || dueAt.isBefore(nextDue))) nextDue = dueAt;
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 6),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (deck.description != null) ...[
            Text(deck.description!, style: TextStyle(color: Colors.grey.shade800, height: 1.4)),
            const SizedBox(height: 10),
          ],
          DeckStatsRow(deck: stats),
          if (cards.isNotEmpty) ...[
            const SizedBox(height: 12),
            if (toStudy > 0)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => CodeCardsRoutes.openStudy(context, deck.id),
                  style: FilledButton.styleFrom(
                    backgroundColor: color,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text("STUDY NOW · $toStudy ${toStudy == 1 ? 'card' : 'cards'}"),
                ),
              )
            else
              Row(
                children: [
                  Icon(Icons.check_circle, color: Colors.green.shade600, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      nextDue == null
                          ? "All caught up!"
                          : "All caught up! Next review ${describeDue(nextDue, now: now)}.",
                      style: TextStyle(color: Colors.grey.shade800, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
