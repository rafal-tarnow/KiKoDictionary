import 'package:flutter/services.dart';

/// Operacje paska narzędzi edytora Markdown. Czyste funkcje na [TextEditingValue]
/// (tekst + zaznaczenie), więc łatwo je testować i nie zależą od widgetów.
abstract final class MarkdownEditing {
  static const String indentUnit = '    ';

  /// Otacza zaznaczenie znacznikami (np. `**` dla pogrubienia). Bez zaznaczenia
  /// wstawia [placeholder] i zaznacza go, żeby od razu można było go nadpisać.
  static TextEditingValue wrap(TextEditingValue value, String before, String after, {String placeholder = 'text'}) {
    final selection = _validSelection(value);
    final selected = selection.textInside(value.text);
    final inner = selected.isEmpty ? placeholder : selected;
    final text = value.text.replaceRange(selection.start, selection.end, '$before$inner$after');
    final innerStart = selection.start + before.length;
    return TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: innerStart, extentOffset: innerStart + inner.length),
    );
  }

  /// Wstawia gotowy fragment (np. ze ściągawki) w miejscu kursora / zamiast zaznaczenia.
  /// [select] - fragment wstawionego tekstu do zaznaczenia (placeholder do nadpisania).
  /// Fragmenty blokowe ([block] = true) trafiają do osobnej linii.
  static TextEditingValue insert(TextEditingValue value, String snippet, {String? select, bool block = false}) {
    final selection = _validSelection(value);
    final before = value.text.substring(0, selection.start);
    final after = value.text.substring(selection.end);
    final leading = block && before.isNotEmpty && !before.endsWith('\n') ? '\n' : '';
    final trailing = block && !after.startsWith('\n') ? '\n' : '';
    final inserted = '$leading$snippet$trailing';
    final start = selection.start + leading.length;

    final selectIndex = select == null ? -1 : snippet.indexOf(select);
    return TextEditingValue(
      text: before + inserted + after,
      selection: selectIndex == -1
          ? TextSelection.collapsed(offset: start + snippet.length)
          : TextSelection(baseOffset: start + selectIndex, extentOffset: start + selectIndex + select!.length),
    );
  }

  /// Blok kodu ```lang ... ``` w osobnych liniach. Zaznaczony tekst trafia do środka,
  /// a kursor ląduje wewnątrz bloku.
  static TextEditingValue codeBlock(TextEditingValue value, {String? language}) {
    final selection = _validSelection(value);
    final selected = selection.textInside(value.text);
    final before = value.text.substring(0, selection.start);
    final after = value.text.substring(selection.end);

    final leading = before.isEmpty || before.endsWith('\n') ? '' : '\n';
    final trailing = after.startsWith('\n') ? '' : '\n';
    final opening = '$leading```${language ?? ''}\n';
    final body = selected.endsWith('\n') ? selected.substring(0, selected.length - 1) : selected;
    final block = '$opening$body\n```$trailing';

    final cursorStart = selection.start + opening.length;
    return TextEditingValue(
      text: before + block + after,
      selection: TextSelection(baseOffset: cursorStart, extentOffset: cursorStart + body.length),
    );
  }

  /// Dodaje [prefix] na początku każdej zaznaczonej linii (nagłówek `# `, lista `- `).
  /// Gdy wszystkie linie już go mają - usuwa (przełącznik).
  static TextEditingValue toggleLinePrefix(TextEditingValue value, String prefix) {
    final range = _lineRange(value);
    final lines = value.text.substring(range.start, range.end).split('\n');
    final allPrefixed = lines.every((line) => line.startsWith(prefix));
    final changed = [
      for (final line in lines) allPrefixed ? line.substring(prefix.length) : '$prefix$line',
    ].join('\n');
    return _replaceLines(value, range, changed);
  }

  /// Numerowana lista `1. `, `2. `... dla zaznaczonych linii.
  static TextEditingValue numberedList(TextEditingValue value) {
    final range = _lineRange(value);
    final lines = value.text.substring(range.start, range.end).split('\n');
    final changed = [for (var i = 0; i < lines.length; i++) '${i + 1}. ${lines[i]}'].join('\n');
    return _replaceLines(value, range, changed);
  }

  /// Wcięcie: bez zaznaczenia wstawia 4 spacje w miejscu kursora,
  /// z zaznaczeniem wielu linii - wcina każdą z nich (jak Tab w edytorze kodu).
  static TextEditingValue indent(TextEditingValue value) {
    final selection = _validSelection(value);
    final selected = selection.textInside(value.text);
    if (!selected.contains('\n')) {
      final text = value.text.replaceRange(selection.start, selection.end, indentUnit);
      return TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: selection.start + indentUnit.length),
      );
    }
    final range = _lineRange(value);
    final lines = value.text.substring(range.start, range.end).split('\n');
    return _replaceLines(value, range, [for (final line in lines) '$indentUnit$line'].join('\n'));
  }

  /// Usuwa do 4 spacji z początku każdej zaznaczonej linii (Shift+Tab).
  static TextEditingValue outdent(TextEditingValue value) {
    final range = _lineRange(value);
    final lines = value.text.substring(range.start, range.end).split('\n');
    final changed = [
      for (final line in lines) line.substring(_leadingSpaces(line).clamp(0, indentUnit.length)),
    ].join('\n');
    if (changed == value.text.substring(range.start, range.end)) return value;
    return _replaceLines(value, range, changed);
  }

  static int _leadingSpaces(String line) {
    var count = 0;
    while (count < line.length && line[count] == ' ') {
      count++;
    }
    return count;
  }

  /// Zaznaczenie po walidacji (np. pole bez fokusu ma selection -1) - wtedy koniec tekstu.
  static TextSelection _validSelection(TextEditingValue value) {
    final selection = value.selection;
    if (!selection.isValid) return TextSelection.collapsed(offset: value.text.length);
    return TextSelection(
      baseOffset: selection.start.clamp(0, value.text.length),
      extentOffset: selection.end.clamp(0, value.text.length),
    );
  }

  /// Zakres pełnych linii obejmujących zaznaczenie.
  static TextRange _lineRange(TextEditingValue value) {
    final selection = _validSelection(value);
    final text = value.text;
    final start = selection.start == 0 ? 0 : text.lastIndexOf('\n', selection.start - 1) + 1;
    var end = text.indexOf('\n', selection.end > selection.start && text[selection.end - 1] == '\n'
        ? selection.end - 1
        : selection.end);
    if (end == -1) end = text.length;
    return TextRange(start: start, end: end);
  }

  /// Po zmianie z zaznaczeniem - zaznaczone zmienione linie; bez zaznaczenia - kursor
  /// na końcu linii (żeby pisanie nie nadpisało np. dopiero co wstawionego `# `).
  static TextEditingValue _replaceLines(TextEditingValue value, TextRange range, String replacement) {
    final text = value.text.replaceRange(range.start, range.end, replacement);
    final end = range.start + replacement.length;
    final collapsed = !value.selection.isValid || value.selection.isCollapsed;
    return TextEditingValue(
      text: text,
      selection: collapsed
          ? TextSelection.collapsed(offset: end)
          : TextSelection(baseOffset: range.start, extentOffset: end),
    );
  }
}
