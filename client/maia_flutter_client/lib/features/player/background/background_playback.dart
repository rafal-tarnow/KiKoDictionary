import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../sentences/data/sentence_model.dart';
import 'android_background_playback.dart';

/// Polecenia z powiadomienia, ekranu blokady i przycisków słuchawek.
abstract interface class PlaybackControls {
  Future<void> play();
  Future<void> pause();
  Future<void> next();
  Future<void> previous();
}

/// Granie, gdy aplikacja jest w tle albo ekran jest zgaszony.
/// Domyślnie nic nie robi: na komputerze i w przeglądarce nie ma czego włączać.
class BackgroundPlayback {
  const BackgroundPlayback();

  /// Przed rozpoczęciem grania. `false` = system teraz na to nie pozwala (np. trwa rozmowa).
  Future<bool> start(PlaybackControls controls) async => true;

  /// Po każdej zmianie: co gra i czy gra. `null` = nie ma czego grać (powiadomienie znika).
  void update(Sentence? sentence, {required bool isPlaying}) {}
}

final backgroundPlaybackProvider = Provider<BackgroundPlayback>((ref) {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) return AndroidBackgroundPlayback();
  return const BackgroundPlayback();
});
