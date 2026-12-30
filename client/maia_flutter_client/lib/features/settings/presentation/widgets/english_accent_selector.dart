import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/speech/english_accent.dart';
import '../../../user/presentation/controllers/user_controller.dart';
import '../controllers/settings_controller.dart';

/// Wybór akcentu wymowy (głośnik przy zdaniach i Player).
class EnglishAccentSelector extends ConsumerStatefulWidget {
  const EnglishAccentSelector({super.key});

  @override
  ConsumerState<EnglishAccentSelector> createState() => _EnglishAccentSelectorState();
}

class _EnglishAccentSelectorState extends ConsumerState<EnglishAccentSelector> {
  /// Akcent w trakcie zapisu - przycisk zmienia się od razu, bez czekania na serwer.
  EnglishAccent? _saving;

  Future<void> _save(EnglishAccent accent) async {
    setState(() => _saving = accent);
    final error = await ref.read(settingsControllerProvider.notifier).updateEnglishAccent(accent);
    if (!mounted) return;
    setState(() => _saving = null);
    if (error == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error), backgroundColor: Colors.red, behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(userControllerProvider.select((user) => user.valueOrNull?.profile?.englishAccent));
    final selected = _saving ?? saved;

    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.record_voice_over_outlined, color: Colors.deepPurple),
                SizedBox(width: 8),
                Expanded(
                  child: Text("English Pronunciation", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              "Accent used to read English sentences aloud. If this device has no such voice, another English voice is used.",
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<EnglishAccent>(
                segments: [
                  for (final accent in EnglishAccent.values) ButtonSegment(value: accent, label: Text(accent.label)),
                ],
                // Pusto tylko, dopóki profil się nie wczyta
                emptySelectionAllowed: true,
                selected: {?selected},
                onSelectionChanged: selected == null || _saving != null
                    ? null
                    : (selection) {
                        if (selection.isNotEmpty) _save(selection.first);
                      },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
