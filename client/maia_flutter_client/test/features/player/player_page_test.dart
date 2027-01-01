import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:maia_flutter_client/core/routing/app_router.dart';
import 'package:maia_flutter_client/core/speech/speech_engine.dart';
import 'package:maia_flutter_client/features/auth/presentation/controllers/auth_controller.dart';
import 'package:maia_flutter_client/features/player/background/background_playback.dart';
import 'package:maia_flutter_client/features/player/data/player_repository.dart';
import 'package:maia_flutter_client/features/user/presentation/controllers/user_controller.dart';
import 'package:maia_flutter_client/main.dart';

import '../../core/routing/routing_fakes.dart';
import '../../core/speech/fake_speech_engine.dart';
import 'player_fakes.dart';

void main() {
  late FakeSpeechEngine speech;
  late FakePlayerRepository repo;
  late GoRouter router;

  Future<void> pumpApp(WidgetTester tester, {bool loggedIn = true, Size size = const Size(360, 740)}) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    speech = FakeSpeechEngine();
    final container = ProviderContainer(overrides: [
      authControllerProvider.overrideWith((ref) => FakeAuthController(loggedIn: loggedIn)),
      userControllerProvider.overrideWith((ref) => FakeUserController(loggedIn ? testUser() : null)),
      speechEngineProvider.overrideWithValue(speech),
      playerRepositoryProvider.overrideWithValue(repo),
      backgroundPlaybackProvider.overrideWithValue(FakeBackgroundPlayback()),
    ]);
    addTearDown(container.dispose);
    router = container.read(appRouterProvider);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const MyApp()));
    await tester.pumpAndSettle();
  }

  Future<void> openFromDrawer(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Player'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  setUp(() => repo = FakePlayerRepository([playerSentence(1), playerSentence(2), playerSentence(3)]));

  testWidgets('z Drawera: play, pauza i granie po przejściu do innej sekcji', (tester) async {
    await pumpApp(tester);
    await openFromDrawer(tester);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/player');

    await tap(tester, find.byTooltip('Play'));
    expect(speech.spoken, ['Sentence 1']);
    expect(find.byIcon(Icons.volume_up), findsOneWidget);

    router.go('/');
    await tester.pumpAndSettle();
    speech.finish();
    await tester.pumpAndSettle();
    expect(speech.spoken, ['Sentence 1', 'Sentence 2']);

    await openFromDrawer(tester);
    await tap(tester, find.byTooltip('Pause'));
    expect(speech.isSpeaking, isFalse);
    expect(find.byTooltip('Play'), findsOneWidget);
  });

  testWidgets('stuknięcie w zdanie gra od niego, a ponowne wstrzymuje; usuwanie z listy', (tester) async {
    await pumpApp(tester);
    await openFromDrawer(tester);

    await tap(tester, find.text('Sentence 2'));
    expect(speech.spoken, ['Sentence 2']);
    await tap(tester, find.text('Sentence 2').last);
    expect(speech.isSpeaking, isFalse);

    await tap(tester, find.byTooltip('Remove from player').at(2));
    expect(find.text('Sentence 3'), findsNothing);
    expect(repo.items.map((s) => s.id), [1, 2]);

    repo.shouldFail = true;
    await tap(tester, find.byTooltip('Remove from player').first);
    expect(find.text('Failed to remove the sentence.'), findsOneWidget);
    expect(find.text('Sentence 1'), findsOneWidget);
  });

  testWidgets('powtarzanie i długość ciszy', (tester) async {
    await pumpApp(tester);
    await openFromDrawer(tester);

    await tap(tester, find.byTooltip('Repeating the whole list'));
    await tap(tester, find.byTooltip('Repeating one sentence'));
    expect(find.byTooltip('Repeat is off'), findsOneWidget);

    await tap(tester, find.byTooltip('Pause between sentences'));
    await tap(tester, find.text('3 s'));
    expect(find.text('3 s'), findsOneWidget);

    await tap(tester, find.byTooltip('Pause between sentences'));
    await tap(tester, find.text('Auto'));
    expect(find.text('Auto'), findsOneWidget);
    expect(repo.settings.isPauseAuto, isTrue);
  });

  testWidgets('tempo: wybór zapisuje się na serwerze, błąd widać i wraca poprzednie', (tester) async {
    await pumpApp(tester);
    await openFromDrawer(tester);
    expect(find.text('1×'), findsOneWidget);

    await tap(tester, find.byTooltip('Speed'));
    await tap(tester, find.text('0.8×'));
    expect(find.text('0.8×'), findsOneWidget);
    expect(repo.settings.speedPercent, 80);

    repo.shouldFail = true;
    await tap(tester, find.byTooltip('Speed'));
    await tap(tester, find.text('1.5×'));
    expect(find.text('0.8×'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('brak głosu widać na stronie', (tester) async {
    await pumpApp(tester);
    speech.available = {};
    await openFromDrawer(tester);
    await tap(tester, find.byTooltip('Play'));
    expect(find.text('This device has no voice for English.'), findsOneWidget);
  });

  testWidgets('pusta lista podpowiada, skąd dodać zdania; błąd serwera pozwala ponowić', (tester) async {
    repo = FakePlayerRepository();
    await pumpApp(tester);
    await openFromDrawer(tester);
    expect(find.text('The player is empty.'), findsOneWidget);

    repo.shouldFail = true;
    await tap(tester, find.byTooltip('Refresh'));
    expect(find.text('Could not load the player.'), findsOneWidget);
    repo
      ..shouldFail = false
      ..items = [playerSentence(7)];
    await tap(tester, find.text('TRY AGAIN'));
    expect(find.text('Zdanie 7'), findsWidgets);
  });

  for (final size in [const Size(320, 568), const Size(740, 360), const Size(1280, 800)]) {
    testWidgets('mieści się na ekranie $size, także z długim zdaniem', (tester) async {
      repo.items = [playerSentence(1, english: 'A very long sentence. ' * 20), playerSentence(2)];
      await pumpApp(tester, size: size);
      router.go('/player');
      await tester.pumpAndSettle();
      expect(find.byTooltip('Play').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('gość trafia do logowania', (tester) async {
    await pumpApp(tester, loggedIn: false);
    router.go('/player');
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.toString(), '/login?from=%2Fplayer');
  });
}
