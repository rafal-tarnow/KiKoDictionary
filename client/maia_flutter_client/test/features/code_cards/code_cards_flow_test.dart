import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:maia_flutter_client/core/routing/app_router.dart';
import 'package:maia_flutter_client/core/widgets/blur_reveal.dart';
import 'package:maia_flutter_client/features/auth/presentation/controllers/auth_controller.dart';
import 'package:maia_flutter_client/features/auth/presentation/login_page.dart';
import 'package:maia_flutter_client/features/code_cards/data/cards_repository.dart';
import 'package:maia_flutter_client/features/code_cards/data/decks_repository.dart';
import 'package:maia_flutter_client/features/code_cards/data/models/review.dart';
import 'package:maia_flutter_client/features/code_cards/presentation/widgets/code_card_tile.dart';
import 'package:maia_flutter_client/features/code_cards/presentation/widgets/markdown_content.dart';
import 'package:maia_flutter_client/features/user/presentation/controllers/user_controller.dart';
import 'package:maia_flutter_client/main.dart';
import '../../core/routing/routing_fakes.dart';
import 'fakes.dart';

/// Moduł Code Cards w całej aplikacji: prawdziwy router (MyApp), podmienione
/// tylko sesja i repozytoria. Ekran o szerokości telefonu - wyłapuje overflow.
void main() {
  late GoRouter router;
  late FakeDecksRepository decks;
  late FakeCardsRepository cards;

  String location() => router.routerDelegate.currentConfiguration.uri.toString();

  Future<void> pumpApp(
    WidgetTester tester, {
    bool loggedIn = true,
    FakeCardsRepository? cardsRepository,
    String? initialPath,
  }) async {
    tester.view.physicalSize = const Size(360 * 3, 740 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    decks = FakeDecksRepository([
      buildDeck(1, name: 'Python basics', cards: 2, newCards: 2, codeLanguage: 'python'),
      buildDeck(2, name: 'SQL joins'),
    ]);
    cards = cardsRepository ??
        FakeCardsRepository([
          buildCard(11, question: 'How to **reverse** a list?', answer: '```python\nitems[::-1]\n```'),
          buildCard(12, question: 'What does `zip` do?', answer: 'Pairs items'),
        ]);

    final container = ProviderContainer(overrides: [
      authControllerProvider.overrideWith((ref) => FakeAuthController(loggedIn: loggedIn)),
      userControllerProvider.overrideWith((ref) => FakeUserController(loggedIn ? testUser() : null)),
      decksRepositoryProvider.overrideWithValue(decks),
      cardsRepositoryProvider.overrideWithValue(cards),
    ]);
    addTearDown(container.dispose);
    router = container.read(appRouterProvider);

    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const MyApp()));
    await tester.pumpAndSettle();
    if (initialPath != null) {
      router.go(initialPath);
      await tester.pumpAndSettle();
    }
  }

  testWidgets('Drawer has a PROGRAMMING section that opens the deck list', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    // Na niskim ekranie telefonu pozycja może być poniżej - Drawer się przewija
    await tester.ensureVisible(find.text('Code Cards'));
    await tester.pumpAndSettle();
    expect(find.text('PROGRAMMING'), findsOneWidget);

    await tester.tap(find.text('Code Cards'));
    await tester.pumpAndSettle();

    expect(location(), '/code');
    expect(find.text('Python basics'), findsOneWidget);
    expect(find.text('2 new'), findsOneWidget);
    expect(find.text('NEW DECK'), findsOneWidget);
  });

  testWidgets('guest sees a teaser on /code and must log in to open a deck', (tester) async {
    await pumpApp(tester, loggedIn: false, initialPath: '/code');
    expect(find.text('Learn programming with flashcards'), findsOneWidget);

    router.go('/code/1');
    await tester.pumpAndSettle();
    expect(location(), '/login?from=%2Fcode%2F1');
    expect(find.byType(LoginPage), findsOneWidget);
  });

  testWidgets('deck shows rendered questions, blurred answers and highlighted code', (tester) async {
    await pumpApp(tester, initialPath: '/code');

    await tester.tap(find.text('Python basics'));
    await tester.pumpAndSettle();

    expect(location(), '/code/1');
    expect(find.text('STUDY NOW · 2 cards'), findsOneWidget);
    expect(find.byType(CodeBlock), findsOneWidget);
    expect(find.text('Python'), findsOneWidget); // etykieta języka nad blokiem kodu
    expect(
      tester.widgetList<BlurReveal>(find.byType(BlurReveal)).every((blur) => blur.isHidden),
      isTrue,
    );

    await tester.tap(find.byTooltip('Show answers'));
    await tester.pumpAndSettle();
    expect(
      tester.widgetList<BlurReveal>(find.byType(BlurReveal)).every((blur) => !blur.isHidden),
      isTrue,
    );
  });

  testWidgets('tapping a card toggles its answer blur; editing only from the menu', (tester) async {
    await pumpApp(tester, initialPath: '/code/1');
    bool firstHidden() => tester.widget<BlurReveal>(find.byType(BlurReveal).first).isHidden;
    final firstQuestion = find.byType(MarkdownContent).first;

    expect(firstHidden(), isTrue);
    await tester.tap(firstQuestion);
    await tester.pumpAndSettle();
    expect(firstHidden(), isFalse);
    expect(location(), '/code/1');

    await tester.tap(firstQuestion);
    await tester.pumpAndSettle();
    expect(firstHidden(), isTrue);
    expect(location(), '/code/1'); // kliknięcie NIE otwiera edytora

    await tester.tap(find.descendant(of: find.byType(CodeCardTile).first, matching: find.byTooltip('More actions')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(location(), '/code/1/cards/11');
  });

  testWidgets('menu "Move to top" reorders cards optimistically and calls the API', (tester) async {
    await pumpApp(tester, initialPath: '/code/1');

    final secondCardMenu = find.descendant(
      of: find.byType(CodeCardTile).at(1),
      matching: find.byTooltip('More actions'),
    );
    await tester.tap(secondCardMenu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to top'));
    await tester.pumpAndSettle();

    expect(cards.actions, ['top 12']);
    final firstQuestion = tester.widget<MarkdownContent>(find.byType(MarkdownContent).first);
    expect(firstQuestion.data, 'What does `zip` do?');
  });

  testWidgets('full-screen editor creates a card and returns to the deck', (tester) async {
    await pumpApp(tester, initialPath: '/code/1');

    await tester.tap(find.text('NEW CARD'));
    await tester.pumpAndSettle();
    expect(location(), '/code/1/cards/new');

    await tester.enterText(find.byType(TextField), 'What is a list comprehension?');
    await tester.tap(find.text('Answer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'A compact loop');
    // Pasek Markdown: blok kodu w języku talii
    await tester.tap(find.byTooltip('Code block'));
    await tester.pumpAndSettle();
    final answerField = tester.widget<TextField>(find.byType(TextField));
    expect(answerField.controller!.text, 'A compact loop\n```python\n\n```\n');

    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();

    expect(location(), '/code/1');
    expect(cards.created.single.question, 'What is a list comprehension?');
    expect(find.text('STUDY NOW · 3 cards'), findsOneWidget);
  });

  testWidgets('editor asks before discarding unsaved changes', (tester) async {
    await pumpApp(tester, initialPath: '/code/1/cards/11');
    expect(find.text('Edit card'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Changed question');
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);

    await tester.tap(find.text('CANCEL'));
    await tester.pumpAndSettle();
    expect(location(), '/code/1/cards/11');

    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DISCARD'));
    await tester.pumpAndSettle();
    expect(location(), '/code/1');
  });

  testWidgets('Markdown help sheet inserts examples at the cursor', (tester) async {
    await pumpApp(tester, initialPath: '/code/1/cards/new');
    TextEditingController field() => tester.widget<TextField>(find.byType(TextField)).controller!;

    await tester.enterText(find.byType(TextField), 'Q ');
    await tester.tap(find.byTooltip('Markdown help'));
    await tester.pumpAndSettle();
    expect(find.text('Markdown cheat sheet'), findsOneWidget);

    final sheetList = find.descendant(of: find.byType(DraggableScrollableSheet), matching: find.byType(Scrollable));
    await tester.scrollUntilVisible(find.text('Bold'), 200, scrollable: sheetList.first);
    await tester.tap(find.text('Bold'));
    await tester.pumpAndSettle();
    expect(find.text('Markdown cheat sheet'), findsNothing);
    expect(field().text, 'Q **bold text**');

    // Pusty blok kodu w języku wybranym z listy w ściągawce
    await tester.tap(find.byTooltip('Markdown help'));
    await tester.pumpAndSettle();
    final cppChip = find.widgetWithText(ActionChip, 'cpp');
    await tester.scrollUntilVisible(cppChip, 200, scrollable: sheetList.first);
    await tester.ensureVisible(cppChip); // zbudowany w cache listy, ale jeszcze poza ekranem
    await tester.pumpAndSettle();
    await tester.tap(cppChip);
    await tester.pumpAndSettle();
    expect(field().text, contains('```cpp\n'));
  });

  testWidgets('editor refuses to save an empty answer', (tester) async {
    await pumpApp(tester, initialPath: '/code/1/cards/new');

    await tester.enterText(find.byType(TextField), 'Only a question');
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();

    expect(find.text('Please enter an answer.'), findsOneWidget);
    expect(cards.created, isEmpty);
    expect(location(), '/code/1/cards/new');
  });

  testWidgets('study session: reveal, rate, "again" repeats the card, then summary', (tester) async {
    final repo = FakeCardsRepository(
      [buildCard(11, question: 'Q one'), buildCard(12, question: 'Q two')],
      reviewBatches: [
        [buildCard(11, question: 'Q one'), buildCard(12, question: 'Q two')],
      ],
    );
    await pumpApp(tester, cardsRepository: repo, initialPath: '/code/1');

    await tester.tap(find.text('STUDY NOW · 2 cards'));
    await tester.pumpAndSettle();
    expect(location(), '/code/1/study');
    expect(find.text('Q one'), findsOneWidget);
    expect(find.text('0 / 2'), findsOneWidget);

    await tester.tap(find.text('SHOW ANSWER'));
    await tester.pumpAndSettle();
    expect(find.text('Answer 11'), findsOneWidget);
    expect(find.text('10m'), findsOneWidget);
    expect(find.text('4d'), findsOneWidget);

    await tester.tap(find.text('Again'));
    await tester.pumpAndSettle();
    expect(find.text('Q two'), findsOneWidget);

    await tester.tap(find.text('SHOW ANSWER'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Good'));
    await tester.pumpAndSettle();
    expect(find.text('Q one'), findsOneWidget); // "Again" -> wraca w tej samej sesji

    await tester.tap(find.text('SHOW ANSWER'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Easy'));
    await tester.pumpAndSettle();

    expect(find.text('Session complete!'), findsOneWidget);
    expect(repo.reviews.map((r) => r.rating), [ReviewRating.again, ReviewRating.good, ReviewRating.easy]);

    await tester.tap(find.text('BACK TO DECK'));
    await tester.pumpAndSettle();
    expect(location(), '/code/1');
    // Karty po ocenie mają termin w przyszłości -> nic do nauki
    expect(find.textContaining('All caught up!'), findsOneWidget);
  });

  testWidgets('study with nothing due shows an empty state', (tester) async {
    await pumpApp(tester, initialPath: '/code/2/study');

    expect(find.text('Nothing to study right now.'), findsOneWidget);
  });

  testWidgets('unknown deck shows "not found" with a way back', (tester) async {
    await pumpApp(tester, initialPath: '/code/999');

    expect(find.text('Deck not found.'), findsOneWidget);
    await tester.tap(find.text('BACK TO DECKS'));
    await tester.pumpAndSettle();
    expect(location(), '/code');
  });

  testWidgets('invalid deck id in the URL goes back to the list', (tester) async {
    await pumpApp(tester, initialPath: '/code/abc');

    expect(location(), '/code');
  });
}
