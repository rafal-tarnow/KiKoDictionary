import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/player_settings.dart';
import '../player_controller.dart';

/// Bieżące zdanie i przyciski odtwarzacza - zawsze widoczne nad listą.
class NowPlayingPanel extends ConsumerWidget {
  const NowPlayingPanel({super.key});

  /// Pozycja "Auto" na liście długości ciszy.
  static const _autoPause = -1;

  static String _pauseLabel(int seconds) => seconds == _autoPause ? "Auto" : "$seconds s";

  /// 80 -> "0.8×", 100 -> "1×"
  static String _speedLabel(int percent) => "${percent % 100 == 0 ? percent ~/ 100 : percent / 100}×";

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playerControllerProvider);
    final controller = ref.read(playerControllerProvider.notifier);
    final current = state.current;
    // Telefon poziomo: jedna linia tekstu, żeby zostało miejsce na listę
    final isLow = MediaQuery.sizeOf(context).height < 480;

    Future<void> showError(Future<String?> saving) async {
      final error = await saving;
      if (error == null || !context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: Colors.red, behavior: SnackBarBehavior.floating),
      );
    }

    return Material(
      color: Colors.white,
      elevation: 3,
      child: Padding(
        padding: EdgeInsets.fromLTRB(8, isLow ? 6 : 16, 8, isLow ? 4 : 12),
        child: Column(
          children: [
            if (current != null) ...[
              Text(
                current.englishText,
                textAlign: TextAlign.center,
                maxLines: isLow ? 1 : 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, height: 1.3),
              ),
              if (!isLow) ...[
                const SizedBox(height: 4),
                Text(
                  current.promptText,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.grey.shade700),
                ),
              ],
            ],
            if (state.playbackError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  state.playbackError!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.w500),
                ),
              ),
            SizedBox(height: isLow ? 4 : 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _RepeatButton(repeat: state.settings.repeat, onPressed: () => showError(controller.cycleRepeat())),
                IconButton(
                  tooltip: "Previous",
                  iconSize: 32,
                  onPressed: state.canPlay ? controller.previous : null,
                  icon: const Icon(Icons.skip_previous),
                ),
                IconButton.filled(
                  tooltip: state.isPlaying ? "Pause" : "Play",
                  iconSize: isLow ? 32 : 40,
                  style: IconButton.styleFrom(backgroundColor: Colors.deepPurple, foregroundColor: Colors.white),
                  onPressed: state.isPlaying ? controller.pause : (state.canPlay ? controller.play : null),
                  icon: Icon(state.isPlaying ? Icons.pause : Icons.play_arrow),
                ),
                IconButton(
                  tooltip: "Next",
                  iconSize: 32,
                  onPressed: state.canPlay ? controller.next : null,
                  icon: const Icon(Icons.skip_next),
                ),
                _OptionMenu(
                  tooltip: "Speed",
                  icon: Icons.speed,
                  value: state.settings.speedPercent,
                  options: PlayerSettings.speedOptions,
                  label: _speedLabel,
                  onSelected: (percent) => showError(controller.setSpeed(percent)),
                ),
                _OptionMenu(
                  tooltip: "Pause between sentences",
                  icon: Icons.timer_outlined,
                  value: state.settings.isPauseAuto ? _autoPause : state.settings.pauseSeconds,
                  options: const [_autoPause, ...PlayerSettings.pauseOptions],
                  label: _pauseLabel,
                  optionLabel: (seconds) => seconds == 0 ? "No pause" : _pauseLabel(seconds),
                  onSelected: (seconds) =>
                      showError(seconds == _autoPause ? controller.setAutoPause() : controller.setPause(seconds)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RepeatButton extends StatelessWidget {
  final PlayerRepeat repeat;
  final VoidCallback onPressed;

  const _RepeatButton({required this.repeat, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: switch (repeat) {
        PlayerRepeat.all => "Repeating the whole list",
        PlayerRepeat.one => "Repeating one sentence",
        PlayerRepeat.off => "Repeat is off",
      },
      onPressed: onPressed,
      icon: Icon(
        repeat == PlayerRepeat.one ? Icons.repeat_one : Icons.repeat,
        color: repeat == PlayerRepeat.off ? Colors.grey.shade400 : Colors.deepPurple,
      ),
    );
  }
}

/// Przycisk z ikoną i wybraną wartością; stuknięcie otwiera listę wartości.
class _OptionMenu extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final int value;
  final List<int> options;
  final String Function(int value) label;

  /// Opis na liście, gdy ma być inny niż na przycisku.
  final String Function(int value)? optionLabel;
  final ValueChanged<int> onSelected;

  const _OptionMenu({
    required this.tooltip,
    required this.icon,
    required this.value,
    required this.options,
    required this.label,
    this.optionLabel,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<int>(
      tooltip: tooltip,
      initialValue: value,
      onSelected: onSelected,
      itemBuilder: (context) => [
        for (final option in options) PopupMenuItem(value: option, child: Text((optionLabel ?? label)(option))),
      ],
      child: SizedBox(
        width: 44,
        height: 48,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 22, color: Colors.grey.shade700),
            // Zawsze jedna linia, także przy powiększonej czcionce systemu
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label(value), style: TextStyle(fontSize: 11, color: Colors.grey.shade700)),
            ),
          ],
        ),
      ),
    );
  }
}
