import 'dart:async';

import 'package:maia_flutter_client/core/speech/speech_engine.dart';

/// "Głos" sterowany z testu: mówi, dopóki test nie wywoła [finish] albo aplikacja [stop].
class FakeSpeechEngine implements SpeechEngine {
  final List<String> spoken = [];
  final List<double> speeds = [];
  /// Język albo wymuszona odmiana, np. "en-GB".
  final List<String> languages = [];
  Set<String> available = {'en', 'pl', 'es'};
  bool failSpeaking = false;
  Completer<Duration>? _current;

  bool get isSpeaking => _current != null;

  /// [readingTime]: ile "trwało" czytanie.
  void finish([Duration readingTime = Duration.zero]) {
    final current = _current;
    _current = null;
    current?.complete(readingTime);
  }

  @override
  Future<bool> setLanguage(String language, {String? preferredLocale}) async {
    languages.add(preferredLocale ?? language);
    return available.contains(language);
  }

  @override
  Future<Duration> speak(String text, {double speed = 1}) {
    if (failSpeaking) throw StateError('no audio');
    if (isSpeaking) throw StateError('Dwa teksty naraz');
    spoken.add(text);
    speeds.add(speed);
    return (_current = Completer<Duration>()).future;
  }

  @override
  Future<void> stop() async => finish();
}
