import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/app_scaffold.dart';
import '../../code_cards_routes.dart';
import '../code_cards_ui.dart';
import '../controllers/decks_controller.dart';
import '../deck_actions.dart';
import '../widgets/code_cards_status_views.dart';
import '../widgets/deck_tile.dart';

/// Poziom 1 (`/code`): talie użytkownika (przeciągalne).
class DeckListView extends ConsumerWidget {
  const DeckListView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(decksControllerProvider);
    final controller = ref.read(decksControllerProvider.notifier);

    return AppScaffold(
      title: "Code Cards",
      actions: [CodeCardsRefreshButton(isLoading: state.isLoading, onPressed: controller.loadDecks)],
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'code_decks_fab',
        onPressed: () => DeckActions.create(context, ref),
        icon: const Icon(Icons.library_add_outlined),
        label: const Text("NEW DECK"),
      ),
      body: Column(
        children: [
          if (state.errorMessage != null)
            CodeCardsErrorBanner(message: state.errorMessage!, onRetry: controller.loadDecks),
          if (state.isLoading && state.decks.isNotEmpty) const LinearProgressIndicator(minHeight: 3),
          Expanded(child: _buildBody(context, ref, state)),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, WidgetRef ref, DecksState state) {
    if (state.isLoading && state.decks.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.decks.isEmpty) {
      return const EmptyState(
        icon: Icons.library_books_outlined,
        title: "You don't have any decks yet.",
        message: "Create a deck for a topic you are learning - e.g. \"Python basics\" or \"SQL joins\".",
      );
    }

    final controller = ref.read(decksControllerProvider.notifier);
    return RefreshIndicator(
      onRefresh: controller.loadDecks,
      child: ReorderableListView.builder(
        padding: const EdgeInsets.only(top: 16, bottom: 88), // odstęp na FAB
        itemCount: state.decks.length,
        buildDefaultDragHandles: false,
        proxyDecorator: codeCardsDragProxyDecorator,
        onReorderItem: (oldIndex, newIndex) async {
          final result = await controller.reorderDecks(oldIndex, newIndex);
          if (context.mounted) CodeCardsUi.showFailure(context, result);
        },
        itemBuilder: (context, index) {
          final deck = state.decks[index];
          // Długie przytrzymanie kafelka = przeciąganie na ekranach dotykowych
          return ReorderableDelayedDragStartListener(
            key: ValueKey(deck.id),
            index: index,
            child: DeckTile(
              deck: deck,
              index: index,
              onOpen: () => CodeCardsRoutes.openDeck(context, deck.id),
              onStudy: () => CodeCardsRoutes.openStudy(context, deck.id),
              onEdit: () => DeckActions.edit(context, ref, deck),
              onDelete: () => DeckActions.delete(context, ref, deck),
            ),
          );
        },
      ),
    );
  }
}
