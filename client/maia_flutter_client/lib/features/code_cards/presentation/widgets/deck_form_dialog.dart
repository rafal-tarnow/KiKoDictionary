import 'package:flutter/material.dart';
import '../../../../core/app_sizes.dart';
import '../../data/models/deck.dart';
import '../../domain/code_languages.dart';
import '../code_cards_ui.dart';

/// Formularz talii. [deck] == null -> tworzenie, w przeciwnym razie edycja.
/// Zwraca [DeckDraft] (albo `null` po anulowaniu).
class DeckFormDialog extends StatefulWidget {
  final Deck? deck;

  const DeckFormDialog({super.key, this.deck});

  static Future<DeckDraft?> show(BuildContext context, {Deck? deck}) {
    return showDialog<DeckDraft>(context: context, builder: (_) => DeckFormDialog(deck: deck));
  }

  @override
  State<DeckFormDialog> createState() => _DeckFormDialogState();
}

class _DeckFormDialogState extends State<DeckFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late String _color;
  String? _codeLanguage;

  bool get _isEditing => widget.deck != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.deck?.name);
    _descriptionController = TextEditingController(text: widget.deck?.description);
    _color = widget.deck?.color ?? CodeCardsUi.defaultColor;
    _codeLanguage = widget.deck?.codeLanguage;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final description = _descriptionController.text.trim();
    Navigator.of(context).pop(DeckDraft(
      name: _nameController.text.trim(),
      description: description.isEmpty ? null : description,
      color: _color,
      codeLanguage: _codeLanguage,
    ));
  }

  @override
  Widget build(BuildContext context) {
    // Język spoza listy (np. ustawiony przez API) też musi dać się wyświetlić
    final languages = [
      ...CodeLanguages.all,
      if (_codeLanguage != null && CodeLanguages.all.every((l) => l.id != _codeLanguage))
        CodeLanguage(_codeLanguage!, _codeLanguage!),
    ];

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSizes.maxMobileWidth * 0.9),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(_isEditing ? Icons.edit_note : Icons.library_add_outlined, color: Colors.deepPurple, size: 28),
                    const SizedBox(width: 12),
                    Text(
                      _isEditing ? "Edit Deck" : "New Deck",
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _nameController,
                  autofocus: !_isEditing,
                  maxLength: 100,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: "Deck name",
                    hintText: "e.g. Python - list comprehensions",
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) => (value == null || value.trim().isEmpty) ? 'Please enter a deck name' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descriptionController,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 1000,
                  decoration: const InputDecoration(
                    labelText: "Description (optional)",
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: _codeLanguage,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: "Default code language",
                    helperText: "Used for new code blocks in the card editor",
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text("None")),
                    for (final language in languages)
                      DropdownMenuItem<String?>(value: language.id, child: Text(language.label)),
                  ],
                  onChanged: (value) => setState(() => _codeLanguage = value),
                ),
                const SizedBox(height: 16),
                Text("Color", style: TextStyle(color: Colors.grey.shade700, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                _ColorPalettePicker(selected: _color, onSelected: (color) => setState(() => _color = color)),
                const SizedBox(height: 24),
                // OverflowBar: na wąskich ekranach przyciski przechodzą pod siebie zamiast się ucinać
                OverflowBar(
                  alignment: MainAxisAlignment.end,
                  overflowAlignment: OverflowBarAlignment.end,
                  spacing: 8,
                  overflowSpacing: 8,
                  children: [
                    TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text("CANCEL")),
                    FilledButton(onPressed: _submit, child: Text(_isEditing ? "SAVE CHANGES" : "CREATE DECK")),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ColorPalettePicker extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onSelected;

  const _ColorPalettePicker({required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final hex in CodeCardsUi.palette)
          Semantics(
            button: true,
            selected: hex == selected.toUpperCase(),
            label: 'Color $hex',
            child: InkWell(
              onTap: () => onSelected(hex),
              customBorder: const CircleBorder(),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: CodeCardsUi.parseHex(hex),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: hex == selected.toUpperCase() ? Colors.black87 : Colors.transparent,
                    width: 2.5,
                  ),
                ),
                child: hex == selected.toUpperCase() ? const Icon(Icons.check, color: Colors.white, size: 18) : null,
              ),
            ),
          ),
      ],
    );
  }
}
