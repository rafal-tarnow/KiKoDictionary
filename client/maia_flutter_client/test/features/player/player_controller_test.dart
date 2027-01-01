import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_flutter_client/core/speech/english_accent.dart';
import 'package:maia_flutter_client/core/speech/speech_controller.dart';
import 'package:maia_flutter_client/core/speech/speech_engine.dart';
import 'package:maia_flutter_client/features/auth/presentation/controllers/auth_controller.dart';
import 'package:maia_flutter_client/features/player/background/background_playback.dart';
import 'package:maia_flutter_client/features/player/data/player_repository.dart';
import 'package:maia_flutter_client/features/player/data/player_settings.dart';
import 'package:maia_flutter_client/features/player/presentation/player_controller.dart';
import 'package:maia_flutter_client/features/user/presentation/controllers/user_controller.dart';

import '../../core/routing/routing_fakes.dart';
import '../../core/speech/fake_speech_engine.dart';
import 'player_fakes.dart';

void main() {
  late FakeSpeechEngine engine;
  late FakePlayerRepository repo;
  late FakeBackgroundPlayback background;
  late FakeAuthController auth;
  late FakeUserController users;
  late ProviderContainer container;

  PlayerController player() => container.read(playerControllerProvider.notifier);
  PlayerState state() => container.read(playerControllerProvider);
  List<int> ids() => state().sentences.map((s) => s.id).toList();

  Future<void> start({PlayerSettings settings = const PlayerSettings(pauseSeconds: 0)}) async {
    repo.settings = settings;
    container = ProviderContainer(overrides: [
      speechEngineProvider.overrideWithValue(engine),
      playerRepositoryProvider.overrideWithValue(repo),
      backgroundPlaybackProvider.overrideWithValue(background),
      authControllerProvider.overrideWith((ref) => auth),
      userControllerProvider.overrideWith((ref) => users),
    ]);
    addTearDown(container.dispose);
    container.listen(playerControllerProvider, (_, _) {});
    await pumpEventQueue();
  }

  /// Głos kończy czytać [times] zdań po kolei.
  Future<void> finish([int times = 1]) async {
    for (var i = 0; i < times; i++) {
      engine.finish();
      await pumpEventQueue();
      await Future<void>.delayed(Duration.zero); // cisza 0 s
      await pumpEventQueue();
    }
  }

  Future<void> run(Future<void> action) async {
    await action;
    await pumpEventQueue();
  }

  setUp(() {
    engine = FakeSpeechEngine();
    repo = FakePlayerRepository([playerSentence(1), playerSentence(2), playerSentence(3)]);
    background = FakeBackgroundPlayback();
    auth = FakeAuthController(loggedIn: true);
    users = FakeUserController(testUser());
  });

  group('odtwarzanie', () {
    test('cała lista w kółko', () async {
      await start();
      expect(state().current?.id, 1);
      await run(player().play());
      await finish(3);
      expect(engine.spoken, ['Sentence 1', 'Sentence 2', 'Sentence 3', 'Sentence 1']);
      expect(state().isPlaying, isTrue);
    });

    test('jedno zdanie w kółko; "następne" zmienia powtarzane zdanie', () async {
      await start(settings: const PlayerSettings(repeat: PlayerRepeat.one, pauseSeconds: 0));
      await run(player().play());
      await finish(2);
      await run(player().next());
      await finish();
      expect(engine.spoken, ['Sentence 1', 'Sentence 1', 'Sentence 1', 'Sentence 2', 'Sentence 2']);
    });

    test('bez powtarzania: gra raz do końca i wraca na początek', () async {
      await start(settings: const PlayerSettings(repeat: PlayerRepeat.off, pauseSeconds: 0));
      await run(player().play());
      await finish(3);
      expect(engine.spoken, hasLength(3));
      expect(state().isPlaying, isFalse);
      expect(state().currentId, 1);
      await run(player().play());
      expect(engine.spoken.last, 'Sentence 1');
    });

    test('pauza ucisza od razu, a wznowienie czyta to samo zdanie od początku', () async {
      await start();
      await run(player().play());
      await finish();
      await run(player().pause());
      expect(engine.isSpeaking, isFalse);
      expect(state().isPlaying, isFalse);
      await finish(2);
      expect(engine.spoken, hasLength(2));
      await run(player().play());
      expect(engine.spoken.last, 'Sentence 2');
    });

    test('poprzednie / następne / stuknięcie w zdanie; końce listy się łączą', () async {
      await start();
      await run(player().previous()); // na pauzie tylko wybiera
      expect(state().currentId, 3);
      expect(engine.spoken, isEmpty);
      await run(player().play());
      await run(player().next());
      await run(player().playSentence(3));
      expect(engine.spoken, ['Sentence 3', 'Sentence 1', 'Sentence 3']);
    });

    test('zdania bez angielskiego tekstu są pomijane', () async {
      repo.items = [playerSentence(1), playerSentence(2, english: ' '), playerSentence(3)];
      await start();
      await run(player().play());
      await finish(2);
      expect(engine.spoken, ['Sentence 1', 'Sentence 3', 'Sentence 1']);

      repo.items = [playerSentence(2, english: '')];
      await run(player().load());
      expect(state().isPlaying, isFalse);
      await run(player().play());
      expect(state().isPlaying, isFalse);
    });

    test('czyta akcentem z ustawień', () async {
      users = FakeUserController(testUser(accent: EnglishAccent.british));
      await start();
      await run(player().play());
      expect(engine.languages, ['en-GB']);
    });

    test('brak głosu zatrzymuje z komunikatem, a ponowne "play" go usuwa', () async {
      engine.available = {'pl'};
      await start();
      await run(player().play());
      expect(state().isPlaying, isFalse);
      expect(state().playbackError, 'This device has no voice for English.');
      engine.available = {'en'};
      await run(player().play());
      expect(state().playbackError, isNull);
      expect(state().isPlaying, isTrue);
    });

    test('głos, który ciągle zawodzi, zatrzymuje odtwarzanie zamiast kręcić się w kółko', () async {
      engine.failSpeaking = true;
      await start();
      await run(player().play());
      await finish(5);
      expect(state().isPlaying, isFalse);
      expect(state().playbackError, 'Could not play the pronunciation.');
    });

    test('głośnik przy zdaniu wstrzymuje Player - w trakcie czytania i w ciszy między zdaniami', () async {
      await start(settings: const PlayerSettings(pauseSeconds: 5));
      final speech = container.read(speechControllerProvider.notifier);

      await run(player().play());
      speech.play(Object(), 'Hello', 'en');
      await pumpEventQueue();
      expect(state().isPlaying, isFalse);
      expect(engine.spoken, ['Sentence 1', 'Hello']);
      await finish();

      await run(player().play());
      engine.finish(); // teraz trwa 5 s ciszy
      await pumpEventQueue();
      expect(state().isPlaying, isTrue);
      speech.play(Object(), 'Hello', 'en');
      await pumpEventQueue();
      expect(state().isPlaying, isFalse);
      expect(engine.isSpeaking, isTrue); // Player nie uciszył głośnika
    });

    test('cisza między zdaniami trwa tyle, ile ustawiono, a pauza ją przerywa', () {
      fakeAsync((async) {
        start(settings: const PlayerSettings(pauseSeconds: 3));
        async.flushMicrotasks();
        async.elapse(Duration.zero);
        player().play();
        async.flushMicrotasks();
        engine.finish();
        async.elapse(const Duration(milliseconds: 2900));
        expect(engine.spoken, ['Sentence 1']);
        async.elapse(const Duration(milliseconds: 200));
        expect(engine.spoken, ['Sentence 1', 'Sentence 2']);

        engine.finish();
        async.elapse(const Duration(seconds: 1));
        player().pause();
        async.elapse(const Duration(minutes: 1));
        expect(engine.spoken, hasLength(2));
        expect(async.pendingTimers, isEmpty);
      });
    });
  });

  group('cisza "Auto"', () {
    test('zależy od czasu czytania; bez pomiaru i przy błędnym pomiarze ma rozsądną długość', () {
      const auto = PlayerSettings(isPauseAuto: true, pauseSeconds: 5);
      expect(auto.pauseAfter(const Duration(seconds: 1)), const Duration(milliseconds: 2200));
      expect(auto.pauseAfter(const Duration(seconds: 5)), const Duration(seconds: 7));
      expect(auto.pauseAfter(null), const Duration(seconds: 2));
      expect(auto.pauseAfter(const Duration(hours: 8)), const Duration(minutes: 1));
      expect(const PlayerSettings(pauseSeconds: 5).pauseAfter(const Duration(seconds: 1)), const Duration(seconds: 5));
    });

    test('każde zdanie dostaje własną', () {
      fakeAsync((async) {
        start(settings: const PlayerSettings(isPauseAuto: true));
        async.elapse(Duration.zero);
        player().play();
        async.flushMicrotasks();

        void expectPause(Duration readingTime, Duration pause) {
          final before = engine.spoken.length;
          engine.finish(readingTime);
          async.elapse(pause - const Duration(milliseconds: 100));
          expect(engine.spoken, hasLength(before));
          async.elapse(const Duration(milliseconds: 200));
          expect(engine.spoken, hasLength(before + 1));
        }

        expectPause(const Duration(seconds: 5), const Duration(seconds: 7));
        expectPause(const Duration(seconds: 1), const Duration(milliseconds: 2200));
        player().pause();
        async.flushMicrotasks();
      });
    });

    test('wybór zapisuje się na serwerze, a wybór sekund ją wyłącza', () async {
      await start();
      expect(await player().setAutoPause(), isNull);
      expect(repo.settings.isPauseAuto, isTrue);
      expect(await player().setPause(3), isNull);
      expect(repo.settings, const PlayerSettings(pauseSeconds: 3));
    });
  });

  group('lista', () {
    test('usunięcie grającego zdania przechodzi do następnego, usunięcie ostatniego zatrzymuje', () async {
      await start();
      await run(player().playSentence(2));
      expect(await player().remove(2), isTrue);
      await pumpEventQueue();
      expect(state().currentId, 3);
      expect(engine.spoken.last, 'Sentence 3');
      expect(repo.items.map((s) => s.id), [1, 3]);

      await player().remove(3);
      await player().remove(1);
      await pumpEventQueue();
      expect(state().isPlaying, isFalse);
      expect(engine.isSpeaking, isFalse);
      expect(state().current, isNull);
    });

    test('usunięcie innego zdania nie przerywa czytania', () async {
      await start();
      await run(player().playSentence(2));
      await player().remove(1);
      await pumpEventQueue();
      expect(engine.spoken, ['Sentence 2']);
      expect(engine.isSpeaking, isTrue);
    });

    test('błąd serwera przy usuwaniu i przestawianiu przywraca listę', () async {
      await start();
      expect(await player().reorder(0, 2), isTrue);
      expect(ids(), [2, 3, 1]);
      expect(repo.items.map((s) => s.id), [2, 3, 1]);

      repo.shouldFail = true;
      final removing = player().remove(3);
      expect(ids(), [2, 1]); // znika od razu, bez czekania na serwer
      expect(await removing, isFalse);
      expect(ids(), [2, 3, 1]);
      expect(await player().reorder(0, 1), isFalse);
      expect(ids(), [2, 3, 1]);
    });

    test('dodanie, ponowne dodanie i błąd serwera', () async {
      repo = FakePlayerRepository([playerSentence(1)], [playerSentence(1), playerSentence(5)]);
      await start();
      expect(await player().add(playerSentence(5)), PlayerAddResult.added);
      expect(await player().add(playerSentence(5)), PlayerAddResult.alreadyAdded);
      await pumpEventQueue();
      expect(ids(), [1, 5]);
      repo.shouldFail = true;
      await expectLater(player().add(playerSentence(1)), throwsA(anything));
    });

    test('edycja i usunięcie zdania w innym miejscu aplikacji', () async {
      await start();
      player().applyEdit(playerSentence(2, english: 'Edited'));
      player().forget(1);
      expect(state().sentences.map((s) => s.englishText), ['Edited', 'Sentence 3']);
      expect(state().currentId, 2);
    });

    test('wylogowanie ucisza i czyści listę, gość nie pyta serwera', () async {
      await start();
      await run(player().play());
      auth.setLoggedIn(false);
      await pumpEventQueue();
      expect(state(), const PlayerState());
      expect(engine.isSpeaking, isFalse);
      expect(background.updates.last, 'null:pause');

      auth.setLoggedIn(true);
      await pumpEventQueue();
      expect(ids(), [1, 2, 3]);
      expect(state().isPlaying, isFalse);
    });
  });

  group('ustawienia i tło', () {
    test('przychodzą z serwera razem z listą; szybkie zmiany zapisują się w całości', () async {
      await start(settings: const PlayerSettings(repeat: PlayerRepeat.one, pauseSeconds: 3, speedPercent: 80));
      expect(state().settings, repo.settings);

      await Future.wait([player().cycleRepeat(), player().cycleRepeat(), player().setPause(5), player().setSpeed(70)]);
      expect(repo.settings, const PlayerSettings(repeat: PlayerRepeat.all, pauseSeconds: 5, speedPercent: 70));
      expect(state().settings, repo.settings);
      expect(repo.settingsUpdates, lessThanOrEqualTo(2)); // kolejne kliknięcia czekają na trwający zapis
    });

    test('tempo działa od następnego zdania', () async {
      await start(settings: const PlayerSettings(pauseSeconds: 0, speedPercent: 80));
      await run(player().play());
      expect(await player().setSpeed(50), isNull);
      await finish();
      expect(engine.speeds, [0.8, 0.5]);
    });

    test('błąd serwera przywraca zapisane i nie przerywa grania', () async {
      await start();
      await run(player().play());
      repo.shouldFail = true;
      final saving = player().setSpeed(70);
      expect(state().settings.speedPercent, 70);
      expect(await saving, isNotEmpty);
      expect(state().settings, const PlayerSettings(pauseSeconds: 0));
      expect(state().isPlaying, isTrue);

      repo.shouldFail = false;
      expect(await player().setSpeed(70), isNull);
      expect(repo.settings.speedPercent, 70);
    });

    test('odświeżenie bierze zmiany z innego urządzenia, ale nie cofa zapisywanej tu', () async {
      await start();
      repo.settings = const PlayerSettings(pauseSeconds: 5);
      await run(player().load());
      expect(state().settings.pauseSeconds, 5);

      final saving = player().setSpeed(60);
      await player().load(); // serwer odpowiada jeszcze starym tempem
      expect(state().settings.speedPercent, 60);
      await saving;
      expect(state().settings, const PlayerSettings(pauseSeconds: 5, speedPercent: 60));
    });

    test('wylogowanie w trakcie zapisu: następny użytkownik ma swoje ustawienia', () async {
      await start();
      final saving = player().setSpeed(60);
      auth.setLoggedIn(false);
      expect(state().settings, const PlayerSettings());
      expect(await saving, isNull);
      repo.settings = const PlayerSettings(pauseSeconds: 1);
      auth.setLoggedIn(true);
      await pumpEventQueue();
      expect(state().settings, const PlayerSettings(pauseSeconds: 1));
    });

    test('powiadomienie dostaje bieżące zdanie i stan, a jego przyciski działają', () async {
      await start();
      await run(player().play());
      await run(background.controls!.next());
      await run(background.controls!.pause());
      await run(background.controls!.play());
      expect(background.updates.skipWhile((u) => !u.endsWith('play')), ['1:play', '2:play', '2:pause', '2:play']);
    });

    test('system nie oddaje dźwięku (np. rozmowa): nie gra i mówi dlaczego', () async {
      background.isAllowed = false;
      await start();
      await run(player().play());
      expect(engine.spoken, isEmpty);
      expect(state().isPlaying, isFalse);
      expect(state().playbackError, isNotNull);
    });
  });
}
