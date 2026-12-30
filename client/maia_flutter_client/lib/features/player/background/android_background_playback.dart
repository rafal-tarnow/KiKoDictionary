import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import '../../sentences/data/sentence_model.dart';
import 'background_playback.dart';

/// Android: usługa "media playback". Dopóki działa, system nie usypia aplikacji przy zgaszonym
/// ekranie, a powiadomienie i ekran blokady mają przyciski. Głos nadal czyta flutter_tts.
class AndroidBackgroundPlayback implements BackgroundPlayback {
  /// Usługę można uruchomić tylko raz w życiu aplikacji.
  static Future<PlayerAudioHandler>? _service;

  final Future<AudioSession> Function() _getSession;
  PlayerAudioHandler? _handler;
  AudioSession? _session;
  PlaybackControls? _controls;
  Sentence? _sentence;
  bool _isPlaying = false;

  /// Pauza wymuszona np. rozmową telefoniczną - po niej granie wraca samo.
  bool _isInterrupted = false;

  AndroidBackgroundPlayback({@visibleForTesting Future<AudioSession> Function()? getSession})
      : _getSession = getSession ?? (() => AudioSession.instance);

  @visibleForTesting
  PlayerAudioHandler? get handler => _handler;

  @override
  Future<bool> start(PlaybackControls controls) async {
    _controls = controls;
    try {
      final handler = _handler ??= await (_service ??= _startService());
      handler.controls = controls;
      _publish();
    } catch (error) {
      // Bez usługi Player nadal gra, dopóki aplikacja jest na ekranie
      debugPrint('Background playback is not available: $error');
      _service = null;
    }
    try {
      final session = _session ??= await _openSession();
      return await session.setActive(true);
    } catch (error) {
      debugPrint('Audio session is not available: $error');
      return true;
    }
  }

  static Future<PlayerAudioHandler> _startService() => AudioService.init(
        builder: PlayerAudioHandler.new,
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'com.example.maia_flutter_client.player',
          androidNotificationChannelName: 'Player',
          // Usługa zostaje też podczas pauzy: Android nie pozwala uruchomić jej ponownie z tła
          androidStopForegroundOnPause: false,
        ),
      );

  Future<AudioSession> _openSession() async {
    final session = await _getSession();
    // Krótki dźwięk powiadomienia nie wstrzymuje czytania (domyślnie zdanie zaczynałoby się od nowa)
    await session.configure(const AudioSessionConfiguration.speech().copyWith(androidWillPauseWhenDucked: false));
    session.becomingNoisyEventStream.listen((_) => _controls?.pause()); // odłączone słuchawki
    session.interruptionEventStream.listen(_onInterruption);
    return session;
  }

  void _onInterruption(AudioInterruptionEvent event) {
    if (event.type == AudioInterruptionType.duck) return;
    if (event.begin) {
      if (!_isPlaying) return;
      // unknown = inna aplikacja przejęła dźwięk na dobre (np. muzyka)
      _isInterrupted = event.type == AudioInterruptionType.pause;
      _controls?.pause();
    } else if (_isInterrupted) {
      _isInterrupted = false;
      _controls?.play();
    }
  }

  @override
  void update(Sentence? sentence, {required bool isPlaying}) {
    if (sentence == _sentence && isPlaying == _isPlaying) return;
    final hasStopped = _isPlaying && !isPlaying;
    _sentence = sentence;
    _isPlaying = isPlaying;
    if (isPlaying) _isInterrupted = false;
    _publish();
    // Oddajemy dźwięk innym aplikacjom; przy przerwaniu nie, bo wtedy system nie powie o jego końcu
    if (hasStopped && !_isInterrupted) unawaited(_session?.setActive(false).catchError((_) => false));
  }

  void _publish() => _handler?.show(_sentence, isPlaying: _isPlaying);
}

class PlayerAudioHandler extends BaseAudioHandler {
  PlaybackControls? controls;

  void show(Sentence? sentence, {required bool isPlaying}) {
    if (sentence != null) {
      mediaItem.add(MediaItem(id: '${sentence.id}', title: sentence.englishText, artist: sentence.promptText));
    }
    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        isPlaying ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
        MediaControl.stop,
      ],
      androidCompactActionIndices: const [0, 1, 2],
      processingState: sentence == null ? AudioProcessingState.idle : AudioProcessingState.ready,
      playing: isPlaying,
    ));
  }

  @override
  Future<void> play() async => controls?.play();

  @override
  Future<void> pause() async => controls?.pause();

  @override
  Future<void> skipToNext() async => controls?.next();

  @override
  Future<void> skipToPrevious() async => controls?.previous();

  /// Zamyka powiadomienie razem z usługą; następne "play" uruchomi ją ponownie.
  @override
  Future<void> stop() async {
    await controls?.pause();
    playbackState.add(PlaybackState(processingState: AudioProcessingState.idle));
  }

  /// Aplikacja wyrzucona z listy ostatnich: gra dalej, a wstrzymana znika razem z powiadomieniem.
  @override
  Future<void> onTaskRemoved() async {
    if (!playbackState.value.playing) await stop();
  }
}
