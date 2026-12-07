import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/models/deck.dart';
import 'code_cards_ui.dart';
import 'controllers/decks_controller.dart';
import 'widgets/code_cards_status_views.dart';
import 'widgets/deck_form_dialog.dart';

/// Akcje na talii wywoływane z kilku miejsc (lista, AppBar talii).
/// Łączą dialog -> kontroler -> komunikat błędu, żeby widoki zostały cienkie.
abstract final class DeckActions {
  static Future<void> create(BuildContext context, WidgetRef ref) async {
    final draft = await DeckFormDialog.show(context);
    if (draft == null || !context.mounted) return;

    final result = await ref.read(decksControllerProvider.notifier).createDeck(draft);
    if (context.mounted) CodeCardsUi.showFailure(context, result);
  }

  static Future<void> edit(BuildContext context, WidgetRef ref, Deck deck) async {
    final draft = await DeckFormDialog.show(context, deck: deck);
    if (draft == null || !context.mounted) return;

    final result = await ref.read(decksControllerProvider.notifier).updateDeck(deck.id, draft);
    if (context.mounted) CodeCardsUi.showFailure(context, result);
  }

  /// [onConfirmed] wywoływane po potwierdzeniu, przed usunięciem - np. strona talii
  /// wraca wtedy do listy, żeby nie pokazywać znikającej talii.
  static Future<void> delete(BuildContext context, WidgetRef ref, Deck deck, {VoidCallback? onConfirmed}) async {
    final confirmed = await showCodeCardsConfirmDialog(
      context,
      title: "Delete Deck",
      message: deck.cardCount == 0
          ? "Are you sure you want to delete \"${deck.name}\"?"
          : "Are you sure you want to delete \"${deck.name}\" and all its ${deck.cardCount} cards? "
              "Your review progress will be lost.",
    );
    if (!confirmed || !context.mounted) return;

    // Zależności pobieramy PRZED onConfirmed: po przejściu do listy ta strona (i jej ref) znika
    final controller = ref.read(decksControllerProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    onConfirmed?.call();

    final result = await controller.deleteDeck(deck.id);
    CodeCardsUi.showFailureOn(messenger, result);
  }
}
