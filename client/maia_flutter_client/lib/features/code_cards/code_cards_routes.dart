import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'presentation/code_cards_page.dart';
import 'presentation/views/card_editor_view.dart';
import 'presentation/views/deck_details_view.dart';
import 'presentation/views/review_view.dart';

/// Trasy modułu Code Cards (sekcja PROGRAMMING w drawerze):
///
/// - `/code`                          lista talii,
/// - `/code/:deckId`                  karty talii,
/// - `/code/:deckId/study`            tryb nauki (spaced repetition),
/// - `/code/:deckId/study/cards/:cardId`  edytor otwarty z trybu nauki (sesja czeka pod spodem),
/// - `/code/:deckId/cards/new`        edytor nowej karty,
/// - `/code/:deckId/cards/:cardId`    edytor istniejącej karty.
///
/// Trasy są zagnieżdżone, więc wejście z linku buduje cały stos (np. [lista, talia, edytor])
/// i "wstecz" zawsze prowadzi poziom wyżej.
abstract final class CodeCardsRoutes {
  static const list = 'code-cards';
  static const listPath = '/code';
  static const deck = 'code-deck';
  static const study = 'code-study';
  static const studyEditCard = 'code-study-card-edit';
  static const newCard = 'code-card-new';
  static const editCard = 'code-card-edit';
  static const deckIdParam = 'deckId';
  static const cardIdParam = 'cardId';

  static StatefulShellBranch branch() => StatefulShellBranch(
        routes: [
          GoRoute(
            path: listPath,
            name: list,
            builder: (context, state) => const CodeCardsPage(),
            routes: [
              GoRoute(
                path: ':$deckIdParam',
                name: deck,
                // Niepoprawne ID w adresie (np. /code/abc) -> lista talii
                redirect: (context, state) => _deckId(state) == null ? listPath : null,
                builder: (context, state) => DeckDetailsView(deckId: _deckId(state)!),
                routes: [
                  GoRoute(
                    path: 'study',
                    name: study,
                    builder: (context, state) => ReviewView(deckId: _deckId(state)!),
                    routes: [
                      GoRoute(
                        path: 'cards/:$cardIdParam',
                        name: studyEditCard,
                        redirect: (context, state) =>
                            _cardId(state) == null ? '$listPath/${state.pathParameters[deckIdParam]}/study' : null,
                        builder: (context, state) => CardEditorView(deckId: _deckId(state)!, cardId: _cardId(state)),
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'cards/new',
                    name: newCard,
                    builder: (context, state) => CardEditorView(deckId: _deckId(state)!),
                  ),
                  GoRoute(
                    path: 'cards/:$cardIdParam',
                    name: editCard,
                    redirect: (context, state) =>
                        _cardId(state) == null ? '$listPath/${state.pathParameters[deckIdParam]}' : null,
                    builder: (context, state) => CardEditorView(deckId: _deckId(state)!, cardId: _cardId(state)),
                  ),
                ],
              ),
            ],
          ),
        ],
      );

  static void openDeck(BuildContext context, int deckId) {
    context.goNamed(deck, pathParameters: {deckIdParam: '$deckId'});
  }

  static void openStudy(BuildContext context, int deckId) {
    context.goNamed(study, pathParameters: {deckIdParam: '$deckId'});
  }

  static void openNewCard(BuildContext context, int deckId) {
    context.goNamed(newCard, pathParameters: {deckIdParam: '$deckId'});
  }

  static void openCard(BuildContext context, int deckId, int cardId) {
    context.goNamed(editCard, pathParameters: {deckIdParam: '$deckId', cardIdParam: '$cardId'});
  }

  /// Edycja w trakcie nauki: "wstecz" i zapis wracają do przerwanej sesji.
  static void openCardFromStudy(BuildContext context, int deckId, int cardId) {
    context.goNamed(studyEditCard, pathParameters: {deckIdParam: '$deckId', cardIdParam: '$cardId'});
  }

  /// Poziom wyżej: zdejmuje stronę ze stosu, a gdy stos jest pusty (strona z linku) - idzie do [fallback].
  static void back(BuildContext context, {int? deckId}) {
    if (context.canPop()) {
      context.pop();
    } else if (deckId != null) {
      openDeck(context, deckId);
    } else {
      context.goNamed(list);
    }
  }

  static int? _deckId(GoRouterState state) => int.tryParse(state.pathParameters[deckIdParam] ?? '');

  static int? _cardId(GoRouterState state) => int.tryParse(state.pathParameters[cardIdParam] ?? '');
}
