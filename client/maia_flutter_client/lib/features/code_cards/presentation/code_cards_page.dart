import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'controllers/code_cards_session_provider.dart';
import 'views/deck_list_view.dart';
import 'widgets/code_cards_guest_view.dart';

/// Strona `/code`: talie zalogowanego użytkownika albo zajawka dla gościa.
/// Pozostałe ekrany to osobne trasy (patrz code_cards_routes.dart).
class CodeCardsPage extends ConsumerWidget {
  const CodeCardsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLoggedIn = ref.watch(codeCardsSessionProvider);
    return isLoggedIn ? const DeckListView() : const CodeCardsGuestView();
  }
}
