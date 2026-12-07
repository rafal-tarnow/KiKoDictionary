import 'package:flutter/material.dart';
import '../../domain/code_languages.dart';
import '../../domain/markdown_editing.dart';
import 'markdown_content.dart';

/// Operacja na treści pola edytora, wybrana w ściągawce.
typedef MarkdownEdit = TextEditingValue Function(TextEditingValue value);

/// Jeden wiersz ściągawki: co wpisać ([syntax]) i jak to wygląda.
class _Example {
  final String title;
  final String syntax;

  /// Fragment zaznaczany po wstawieniu - od razu można go nadpisać.
  final String? select;
  final bool block;

  const _Example(this.title, this.syntax, {this.select, this.block = false});
}

const _examples = [
  _Example('Bold', '**bold text**', select: 'bold text'),
  _Example('Italic', '_italic text_', select: 'italic text'),
  _Example('Inline code', '`len(items)`', select: 'len(items)'),
  _Example('Heading', '## Heading', select: 'Heading', block: true),
  _Example('Bulleted list', '- first\n- second', select: 'first', block: true),
  _Example('Numbered list', '1. first\n2. second', select: 'first', block: true),
  _Example('Quote / note', '> Remember: lists are mutable', select: 'Remember: lists are mutable', block: true),
  _Example('Link', '[Python docs](https://docs.python.org)', select: 'Python docs'),
  _Example('Table', '| Type | Mutable |\n|---|---|\n| list | yes |\n| tuple | no |', block: true),
  _Example('Strikethrough', '~~old way~~', select: 'old way'),
];

/// Ściągawka Markdown w arkuszu od dołu (kontekst edytora zostaje widoczny pod spodem).
///
/// Każdy przykład pokazuje składnię i od razu efekt; stuknięcie wstawia go w miejscu kursora.
/// Zwraca operację do wykonania na polu albo `null`, gdy arkusz zamknięto bez wyboru.
Future<MarkdownEdit?> showMarkdownCheatSheet(BuildContext context, {String? deckLanguage}) {
  return showModalBottomSheet<MarkdownEdit>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scrollController) =>
          _CheatSheetContent(scrollController: scrollController, deckLanguage: deckLanguage),
    ),
  );
}

class _CheatSheetContent extends StatelessWidget {
  final ScrollController scrollController;
  final String? deckLanguage;

  const _CheatSheetContent({required this.scrollController, this.deckLanguage});

  void _pick(BuildContext context, MarkdownEdit edit) => Navigator.of(context).pop(edit);

  @override
  Widget build(BuildContext context) {
    final sectionStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w800,
      letterSpacing: 1.1,
      color: Colors.deepPurple.shade400,
    );

    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        const Text("Markdown cheat sheet", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(
          "Tap an example to insert it at the cursor.",
          style: TextStyle(color: Colors.grey.shade600),
        ),
        const SizedBox(height: 20),
        Text("CODE BLOCK", style: sectionStyle),
        const SizedBox(height: 8),
        _ExampleTile(
          example: _Example('Code block', '```${deckLanguage ?? 'cpp'}\nint main() {\n    return 0;\n}\n```'),
          onTap: () => _pick(context, (value) => MarkdownEditing.codeBlock(value, language: deckLanguage ?? 'cpp')),
        ),
        const SizedBox(height: 8),
        Text(
          "Write the language after the opening ``` to get syntax highlighting. Tap a language to insert an empty block:",
          style: TextStyle(color: Colors.grey.shade700, height: 1.4),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final language in CodeLanguages.all)
              ActionChip(
                label: Text(language.id, style: codeTextStyle.copyWith(fontSize: 13)),
                tooltip: language.label,
                visualDensity: VisualDensity.compact,
                onPressed: () => _pick(context, (value) => MarkdownEditing.codeBlock(value, language: language.id)),
              ),
          ],
        ),
        const SizedBox(height: 24),
        Text("TEXT", style: sectionStyle),
        const SizedBox(height: 8),
        for (final example in _examples)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _ExampleTile(
              example: example,
              onTap: () => _pick(
                context,
                (value) => MarkdownEditing.insert(
                  value,
                  example.syntax,
                  select: example.select,
                  block: example.block,
                ),
              ),
            ),
          ),
        const SizedBox(height: 16),
        Text("TIPS", style: sectionStyle),
        const SizedBox(height: 8),
        const _Tip(icon: Icons.keyboard_return, text: "Leave an empty line to start a new paragraph."),
        const _Tip(icon: Icons.keyboard_tab, text: "Tab / Shift+Tab indent code (also the toolbar buttons)."),
        const _Tip(icon: Icons.visibility_outlined, text: "Use the eye icon to preview the card before saving."),
        const _Tip(icon: Icons.save_outlined, text: "Ctrl+S saves the card."),
      ],
    );
  }
}

/// Składnia (czcionka kodu) obok podglądu efektu.
class _ExampleTile extends StatelessWidget {
  final _Example example;
  final VoidCallback onTap;

  const _ExampleTile({required this.example, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.grey.shade50,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Semantics(
          button: true,
          label: "Insert ${example.title}",
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(example.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    Icon(Icons.add_circle_outline, size: 20, color: Colors.deepPurple.shade300),
                  ],
                ),
                const SizedBox(height: 8),
                // Co wpisać
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: Text(example.syntax, style: codeTextStyle.copyWith(color: Colors.black87)),
                ),
                const SizedBox(height: 8),
                // Jak to wygląda
                ExcludeSemantics(child: MarkdownContent(data: example.syntax, fontSize: 14)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tip extends StatelessWidget {
  final IconData icon;
  final String text;

  const _Tip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Colors.grey.shade600),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: Colors.grey.shade800, height: 1.35))),
        ],
      ),
    );
  }
}
