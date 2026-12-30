import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_flutter_client/features/player/background/android_background_playback.dart';
import 'package:maia_flutter_client/features/player/background/background_playback.dart';

import 'player_fakes.dart';

/// Dźwięk systemu Android sterowany z testu (kto ma "głos", rozmowy, słuchawki).
class _FakeAudioSession extends Fake implements AudioSession {
  final interruptions = StreamController<AudioInterruptionEvent>.broadcast(sync: true);
  final noisy = StreamController<void>.broadcast(sync: true);
  AudioSessionConfiguration? config;
  bool isActive = false;

  @override
  Stream<AudioInterruptionEvent> get interruptionEventStream => interruptions.stream;

  @override
  Stream<void> get becomingNoisyEventStream => noisy.stream;

  @override
  Future<void> configure(AudioSessionConfiguration configuration) async => config = configuration;

  @override
  Future<bool> setActive(
    bool active, {
    AVAudioSessionSetActiveOptions? avAudioSessionSetActiveOptions,
    AndroidAudioFocusGainType? androidAudioFocusGainType,
    AndroidAudioAttributes? androidAudioAttributes,
    bool? androidWillPauseWhenDucked,
    AudioSessionConfiguration fallbackConfiguration = const AudioSessionConfiguration.music(),
  }) async {
    isActive = active;
    return true;
  }
}

/// Najprostszy odtwarzacz: tylko stan "gra / nie gra", zgłaszany jak w PlayerController.
class _FakePlayer implements PlaybackControls {
  final BackgroundPlayback background;
  bool isPlaying = false;
  final List<String> skips = [];

  _FakePlayer(this.background);

  Future<void> _set(bool value) async {
    isPlaying = value;
    background.update(playerSentence(1), isPlaying: value);
    if (value) await background.start(this);
  }

  @override
  Future<void> play() => _set(true);
  @override
  Future<void> pause() => _set(false);
  @override
  Future<void> next() async => skips.add('next');
  @override
  Future<void> previous() async => skips.add('previous');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Pamięć podręczna okładek w audio_service (nieużywana, ale tworzona przy starcie)
  final cache = Directory.systemTemp.createTempSync('player_test');
  setUpAll(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => cache.path,
      ));
  tearDownAll(() => cache.deleteSync(recursive: true));

  // Jeden test, bo usługę można uruchomić tylko raz w życiu aplikacji
  test('powiadomienie, rozmowa telefoniczna, inna aplikacja i odłączone słuchawki', () async {
    final session = _FakeAudioSession();
    final background = AndroidBackgroundPlayback(getSession: () async => session);
    final player = _FakePlayer(background);
    void interrupt(bool begin, AudioInterruptionType type) =>
        session.interruptions.add(AudioInterruptionEvent(begin, type));

    background.update(playerSentence(1), isPlaying: false);
    expect(background.handler, isNull); // samo otwarcie Playera nie włącza usługi

    await player.play();
    final handler = background.handler!;
    expect(handler.mediaItem.value?.title, 'Sentence 1');
    expect(handler.mediaItem.value?.artist, 'Zdanie 1');
    expect(handler.playbackState.value.playing, isTrue);
    expect(handler.playbackState.value.processingState, AudioProcessingState.ready);
    expect(session.isActive, isTrue);
    expect(session.config?.androidWillPauseWhenDucked, isFalse);

    // Przyciski w powiadomieniu i na słuchawkach
    await handler.skipToNext();
    await handler.skipToPrevious();
    expect(player.skips, ['next', 'previous']);
    await handler.pause();
    expect(player.isPlaying, isFalse);
    expect(handler.playbackState.value.controls, contains(MediaControl.play));
    expect(session.isActive, isFalse); // inne aplikacje mogą grać
    await handler.play();
    expect(player.isPlaying, isTrue);

    // Krótki dźwięk nie przerywa
    interrupt(true, AudioInterruptionType.duck);
    interrupt(false, AudioInterruptionType.duck);
    expect(player.isPlaying, isTrue);

    // Rozmowa: pauza i samoczynny powrót
    interrupt(true, AudioInterruptionType.pause);
    expect(player.isPlaying, isFalse);
    expect(session.isActive, isTrue); // bez tego system nie powie o końcu rozmowy
    interrupt(false, AudioInterruptionType.pause);
    await pumpEventQueue();
    expect(player.isPlaying, isTrue);

    // Muzyka w innej aplikacji: pauza bez powrotu
    interrupt(true, AudioInterruptionType.unknown);
    interrupt(false, AudioInterruptionType.pause);
    expect(player.isPlaying, isFalse);

    // Odłączone słuchawki
    await player.play();
    session.noisy.add(null);
    expect(player.isPlaying, isFalse);

    // Wyrzucenie z ostatnich aplikacji: grający gra dalej, wstrzymany znika
    await player.play();
    await handler.onTaskRemoved();
    expect(player.isPlaying, isTrue);
    await player.pause();
    await handler.onTaskRemoved();
    expect(handler.playbackState.value.processingState, AudioProcessingState.idle);

    // Po zamknięciu powiadomienia można zacząć od nowa, a wylogowanie je zamyka
    await player.play();
    expect(handler.playbackState.value.processingState, AudioProcessingState.ready);
    background.update(null, isPlaying: false);
    expect(handler.playbackState.value.processingState, AudioProcessingState.idle);
    expect(session.isActive, isFalse);
  });
}
