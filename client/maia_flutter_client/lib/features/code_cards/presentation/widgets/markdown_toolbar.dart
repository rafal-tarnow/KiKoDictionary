import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../domain/markdown_editing.dart';

/// Pasek formatowania nad klawiaturą (edytor karty). Działa na [controller]
/// aktywnego pola; operacje tekstowe są w [MarkdownEditing].
///
/// `TextFieldTapRegion` sprawia, że stuknięcie w przycisk nie zabiera fokusu
/// z pola tekstowego - klawiatura na telefonie zostaje otwarta.
class MarkdownToolbar extends StatelessWidget {
  final TextEditingController controller;

  /// Domyślny język bloku kodu (z ustawień talii).
  final String? codeLanguage;

  const MarkdownToolbar({super.key, required this.controller, this.codeLanguage});

  void _apply(TextEditingValue Function(TextEditingValue value) operation) {
    controller.value = operation(controller.value);
  }

  @override
  Widget build(BuildContext context) {
    final buttons = <({IconData icon, String tooltip, VoidCallback onPressed})>[
      (
        icon: Icons.data_object,
        tooltip: "Code block",
        onPressed: () => _apply((v) => MarkdownEditing.codeBlock(v, language: codeLanguage)),
      ),
      (icon: Icons.code, tooltip: "Inline code", onPressed: () => _apply((v) => MarkdownEditing.wrap(v, '`', '`', placeholder: 'code'))),
      (icon: Icons.format_indent_increase, tooltip: "Indent (Tab)", onPressed: () => _apply(MarkdownEditing.indent)),
      (icon: Icons.format_indent_decrease, tooltip: "Outdent (Shift+Tab)", onPressed: () => _apply(MarkdownEditing.outdent)),
      (icon: Icons.format_bold, tooltip: "Bold", onPressed: () => _apply((v) => MarkdownEditing.wrap(v, '**', '**'))),
      (icon: Icons.format_italic, tooltip: "Italic", onPressed: () => _apply((v) => MarkdownEditing.wrap(v, '_', '_'))),
      (icon: Icons.title, tooltip: "Heading", onPressed: () => _apply((v) => MarkdownEditing.toggleLinePrefix(v, '## '))),
      (
        icon: Icons.format_list_bulleted,
        tooltip: "Bulleted list",
        onPressed: () => _apply((v) => MarkdownEditing.toggleLinePrefix(v, '- ')),
      ),
      (icon: Icons.format_list_numbered, tooltip: "Numbered list", onPressed: () => _apply(MarkdownEditing.numberedList)),
    ];

    return TextFieldTapRegion(
      child: Material(
        color: Colors.grey.shade100,
        child: SafeArea(
          top: false,
          child: Container(
            height: 48,
            decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.grey.shade300))),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              children: [
                for (final button in buttons)
                  IconButton(
                    tooltip: button.tooltip,
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      button.onPressed();
                    },
                    icon: Icon(button.icon),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
