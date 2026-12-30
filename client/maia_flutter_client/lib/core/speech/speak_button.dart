import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../constants/app_languages.dart';
import 'speech_controller.dart';

/// Przycisk wymowy: odtwarza [text], a drugie kliknięcie zatrzymuje.
/// Gdy znika z ekranu (np. następne zdanie w nauce), jego odtwarzanie cichnie.
class SpeakButton extends ConsumerStatefulWidget {
  final String text;

  /// Kod języka tekstu, np. "en".
  final String language;
  final double iconSize;
  final ButtonStyle? style;

  const SpeakButton({super.key, required this.text, required this.language, this.iconSize = 24, this.style});

  @override
  ConsumerState<SpeakButton> createState() => _SpeakButtonState();
}

class _SpeakButtonState extends ConsumerState<SpeakButton> {
  // Pobrany od razu, bo w dispose() `ref` już nie działa
  late final SpeechController _speech;

  @override
  void initState() {
    super.initState();
    _speech = ref.read(speechControllerProvider.notifier);
  }

  @override
  void dispose() {
    // Po zakończeniu przebudowy ekranu - w jej trakcie nie wolno zmieniać stanu providera
    Future.microtask(() => _speech.stop(this));
    super.dispose();
  }

  Future<void> _toggle() async {
    // Aktualny stan, a nie ten z ostatniego build(): szybkie drugie kliknięcie też ma zatrzymać
    if (identical(ref.read(speechControllerProvider), this)) return _speech.stop(this);

    final result = await _speech.play(this, widget.text, widget.language);
    if (result == SpeechResult.ok || !mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            result == SpeechResult.noVoice
                ? "This device has no voice for ${AppLanguages.getName(widget.language)}."
                : "Could not play the pronunciation.",
          ),
          behavior: SnackBarBehavior.floating,
          showCloseIcon: true,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final isPlaying = ref.watch(speechControllerProvider.select((owner) => identical(owner, this)));

    return IconButton(
      tooltip: isPlaying ? "Stop" : "Play pronunciation",
      onPressed: _toggle,
      style: widget.style,
      iconSize: widget.iconSize,
      icon: Icon(
        isPlaying ? Icons.stop_circle_outlined : Icons.volume_up_outlined,
        color: isPlaying ? Colors.deepPurple : Colors.grey.shade700,
      ),
    );
  }
}
