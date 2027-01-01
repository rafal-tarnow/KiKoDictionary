import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/user/presentation/english_accent_provider.dart';
import 'speech_engine.dart';

enum SpeechResult { ok, noVoice, failed }

/// Odtwarzanie wymowy: w całej aplikacji gra najwyżej jeden tekst naraz.
/// Stan to właściciel grającego tekstu (przycisk) albo `null`, gdy jest cisza.
class SpeechController extends Notifier<Object?> {
  /// Numer ostatniego polecenia - starsze, przerwane odtwarzanie nie rusza już stanu.
  int _run = 0;
  late SpeechEngine _engine;
  bool _isDisposed = false;

  @override
  Object? build() {
    _engine = ref.watch(speechEngineProvider);
    _isDisposed = false;
    ref.onDispose(() {
      _isDisposed = true;
      _run++;
    });
    return null;
  }

  /// [onFinished] dostaje czas czytania; wywoływane tylko, gdy tekst wybrzmiał do końca.
  Future<SpeechResult> play(
    Object owner,
    String text,
    String language, {
    double speed = 1,
    void Function(Duration readingTime)? onFinished,
  }) async {
    final run = ++_run;
    state = owner;
    try {
      await _engine.stop();
      if (run != _run) return SpeechResult.ok;

      final hasVoice = await _engine.setLanguage(
        language,
        preferredLocale: language == 'en' ? ref.read(englishAccentProvider).locale : null,
      );
      if (run != _run) return SpeechResult.ok;
      if (!hasVoice) return SpeechResult.noVoice;

      var readingTime = Duration.zero;
      for (final part in splitForSpeech(text)) {
        readingTime += await _engine.speak(part, speed: speed);
        if (run != _run) return SpeechResult.ok;
      }
      onFinished?.call(readingTime);
      return SpeechResult.ok;
    } catch (_) {
      return run == _run ? SpeechResult.failed : SpeechResult.ok;
    } finally {
      if (run == _run) state = null;
    }
  }

  /// Ucisza tekst odtwarzany przez [owner]; cudzego odtwarzania nie przerywa.
  Future<void> stop(Object owner) async {
    if (_isDisposed || state != owner) return;
    _run++;
    state = null;
    await _engine.stop();
  }
}

final speechControllerProvider = NotifierProvider<SpeechController, Object?>(SpeechController.new);

/// Dzieli długi tekst na części, najchętniej na granicy zdań, potem przecinków i spacji.
/// Chrome potrafi urwać czytanie po kilkunastu sekundach.
List<String> splitForSpeech(String text, {int maxLength = 160}) {
  final parts = <String>[];
  var rest = text.trim().replaceAll(RegExp(r'\s+'), ' ');
  while (rest.length > maxLength) {
    final window = rest.substring(0, maxLength + 1);
    var cut = -1;
    for (final boundary in [RegExp(r'[.!?…] '), RegExp(r'[,;:] '), RegExp(' ')]) {
      final index = window.lastIndexOf(boundary);
      if (index > 0) {
        cut = boundary.pattern == ' ' ? index : index + 1;
        break;
      }
    }
    if (cut == -1) cut = maxLength;
    parts.add(rest.substring(0, cut).trim());
    rest = rest.substring(cut).trim();
  }
  if (rest.isNotEmpty) parts.add(rest);
  return parts;
}
