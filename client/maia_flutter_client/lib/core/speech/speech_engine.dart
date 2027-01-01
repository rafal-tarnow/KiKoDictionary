import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Źródło głosu. Ekrany znają tylko ten interfejs, więc głos z urządzenia można kiedyś
/// zastąpić np. nagraniami z serwera bez zmian w UI.
abstract class SpeechEngine {
  /// Wybiera głos dla języka ("en"), najchętniej w odmianie [preferredLocale] ("en-GB").
  /// Gdy jej nie ma, używa innej odmiany; `false` = urządzenie nie ma tego języka wcale.
  Future<bool> setLanguage(String language, {String? preferredLocale});

  /// Kończy się, gdy tekst został przeczytany albo przerwany przez [stop].
  /// [speed]: 1 = zwykłe tempo, 0.5 = dwa razy wolniej.
  /// Zwraca czas czytania, bez czekania na start głosu.
  Future<Duration> speak(String text, {double speed = 1});

  /// Kończy się dopiero, gdy głos naprawdę ucichnie i można zacząć następny tekst.
  Future<void> stop();
}

final speechEngineProvider = Provider<SpeechEngine>((ref) {
  final engine = DeviceSpeechEngine();
  ref.onDispose(engine.stop);
  return engine;
});

/// Głos wbudowany w telefon albo przeglądarkę (flutter_tts).
class DeviceSpeechEngine implements SpeechEngine {
  /// Wymowa używana, gdy urządzenie ma kilka odmian języka (np. en-AU, en-GB, en-US).
  static const _preferredLocales = {
    'en': 'en-US',
    'pl': 'pl-PL',
    'es': 'es-ES',
    'de': 'de-DE',
    'fr': 'fr-FR',
    'uk': 'uk-UA',
  };

  /// Po tym czasie bez dźwięku uznajemy, że głos nie działa (inaczej przycisk zostałby w stanie "gra").
  static const _startTimeout = Duration(seconds: 8);

  /// W przeglądarce (wersja Wasm) wtyczka gubi zdarzenia o błędzie i przerwaniu, więc nie można
  /// czekać na nie bez końca. Po przerwaniu cisza zapada tam niemal od razu.
  static const _stopTimeout = kIsWeb ? Duration(milliseconds: 250) : Duration(seconds: 1);

  /// Z dużym zapasem: zwykłe tempo to ok. 15 znaków na sekundę.
  static Duration _finishTimeout(String text) => Duration(seconds: 10 + text.length ~/ 4);

  final FlutterTts _tts;
  double _speed = 1;
  Completer<void>? _started;
  Completer<void>? _finished;

  DeviceSpeechEngine([FlutterTts? tts]) : _tts = tts ?? FlutterTts() {
    // Zdarzenia zamiast awaitSpeakCompletion: w przeglądarce po błędzie albo przerwaniu
    // tamto oczekiwanie nigdy się nie kończy.
    _tts.setStartHandler(_onStarted);
    _tts.setCompletionHandler(_onFinished);
    _tts.setCancelHandler(_onFinished);
    _tts.setErrorHandler(_onError);
  }

  void _onStarted() {
    if (_started?.isCompleted == false) _started!.complete();
  }

  void _onFinished() {
    _onStarted();
    if (_finished?.isCompleted == false) _finished!.complete();
  }

  void _onError(dynamic error) {
    // Przeglądarka zgłasza przerwanie (stop) jako błąd
    if (error == 'interrupted' || error == 'canceled') return _onFinished();
    _onStarted();
    if (_finished?.isCompleted == false) _finished!.completeError(StateError('Speech failed: $error'));
  }

  @override
  Future<bool> setLanguage(String language, {String? preferredLocale}) async {
    final preferred = preferredLocale ?? _preferredLocales[language] ?? language;
    // Android sam odpowiada, czy ma daną odmianę albo język
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return await _tts.setLanguage(preferred) == 1 || await _tts.setLanguage(language) == 1;
    }

    final locale = matchLocale(await _availableLocales(), language, preferred);
    if (locale == null) return false;
    await _tts.setLanguage(locale);
    return true;
  }

  Future<List<String>> _availableLocales() async {
    if (!kIsWeb) return [for (final locale in await _tts.getLanguages as List) '$locale'];

    // Przeglądarka wczytuje listę głosów w tle - pierwsze pytanie może zwrócić pustą listę
    for (var attempt = 0; attempt < 10; attempt++) {
      final voices = await _tts.getVoices as List;
      if (voices.isNotEmpty) return [for (final voice in voices) '${(voice as Map)['locale']}'];
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return const [];
  }

  /// Każda platforma liczy tempo inaczej - tu wtyczka dostaje jej własną wartość dla [speed].
  @visibleForTesting
  static double platformRate(double speed) {
    if (kIsWeb) return speed;
    // Windows dodaje 0.5, pozostałe mnożą przez 2 (zwykłe tempo to wszędzie 0.5)
    return defaultTargetPlatform == TargetPlatform.windows ? speed - 0.5 : speed / 2;
  }

  @override
  Future<Duration> speak(String text, {double speed = 1}) async {
    // Dopóki nikt nie zmienił tempa, zostaje to z ustawień systemu
    if (speed != _speed) {
      await _tts.setSpeechRate(platformRate(speed));
      _speed = speed;
    }
    final started = _started = Completer<void>();
    final finished = _finished = Completer<void>();
    // Błąd może przyjść, zanim zaczniemy czekać na koniec - nie jest wtedy "nieobsłużony"
    finished.future.ignore();
    // 0 = silnik kończy jeszcze poprzedni tekst (Windows zgłasza koniec chwilę za wcześnie)
    for (var attempt = 0; attempt < 5 && await _tts.speak(text) == 0; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await started.future.timeout(_startTimeout);
    final reading = Stopwatch()..start();
    await finished.future.timeout(_finishTimeout(text));
    return reading.elapsed;
  }

  @override
  Future<void> stop() async {
    final finished = _finished;
    if (finished == null || finished.isCompleted) return;
    // Przeglądarka ignoruje "stop" wysłany, zanim głos ruszy
    await _started!.future.timeout(const Duration(seconds: 1), onTimeout: () {});
    await _tts.stop();
    await finished.future.timeout(_stopTimeout, onTimeout: _onFinished).catchError((_) {});
  }
}

/// Dopasowuje język ("en") do nazw używanych przez system: "en-US", "en_US" albo "en".
@visibleForTesting
String? matchLocale(List<String> available, String language, String preferred) {
  String normalize(String locale) => locale.replaceAll('_', '-').toLowerCase();

  final matching = available.where((locale) => normalize(locale).split('-').first == language.toLowerCase());
  return matching.where((locale) => normalize(locale) == normalize(preferred)).firstOrNull ?? matching.firstOrNull;
}
