import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import '../../domain/code_languages.dart';
import 'code_highlighter.dart';

/// Czcionka o stałej szerokości: na web/Linux/Android "monospace", na Windows Consolas, na Apple Menlo.
const TextStyle codeTextStyle = TextStyle(
  fontFamily: 'monospace',
  fontFamilyFallback: ['Consolas', 'Menlo', 'Courier New'],
  fontSize: 13,
  height: 1.45,
);

/// Wyrenderowany Markdown pytania / odpowiedzi: nagłówki, listy, `kod` w linii
/// i bloki ```kodu``` z kolorowaniem składni, przewijaniem w poziomie i kopiowaniem.
class MarkdownContent extends StatelessWidget {
  final String data;

  /// Bazowy rozmiar tekstu (pytanie na liście może być mniejsze niż w trybie nauki).
  final double fontSize;

  const MarkdownContent({super.key, required this.data, this.fontSize = 15});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = MarkdownStyleSheet.fromTheme(theme);
    final bodyStyle = TextStyle(fontSize: fontSize, height: 1.45, color: Colors.black87);

    return MarkdownBody(
      data: data,
      softLineBreak: true,
      builders: {'pre': _CodeBlockBuilder()},
      styleSheet: base.copyWith(
        p: bodyStyle,
        listBullet: bodyStyle,
        h1: TextStyle(fontSize: fontSize + 7, fontWeight: FontWeight.bold, color: Colors.black87),
        h2: TextStyle(fontSize: fontSize + 4, fontWeight: FontWeight.bold, color: Colors.black87),
        h3: TextStyle(fontSize: fontSize + 2, fontWeight: FontWeight.bold, color: Colors.black87),
        code: codeTextStyle.copyWith(
          fontSize: fontSize - 1.5,
          color: Colors.deepPurple.shade700,
          backgroundColor: Colors.deepPurple.shade50,
        ),
        // Blok kodu rysuje _CodeBlockBuilder - bez domyślnej ramki pakietu
        codeblockDecoration: const BoxDecoration(),
        codeblockPadding: EdgeInsets.zero,
        blockquoteDecoration: BoxDecoration(
          color: Colors.grey.shade100,
          border: Border(left: BorderSide(color: Colors.deepPurple.shade200, width: 4)),
        ),
        blockSpacing: 10,
      ),
    );
  }
}

/// Buduje cały element `pre` (blok kodu) zamiast domyślnego renderowania pakietu.
class _CodeBlockBuilder extends MarkdownElementBuilder {
  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    var code = element.textContent;
    if (code.endsWith('\n')) code = code.substring(0, code.length - 1);

    // ```python -> <pre><code class="language-python">
    String? language;
    final codeElement = element.children?.whereType<md.Element>().firstOrNull;
    final className = codeElement?.attributes['class'];
    if (className != null && className.startsWith('language-')) {
      language = className.substring('language-'.length);
    }
    return CodeBlock(code: code, language: language);
  }
}

/// Ciemny blok kodu (styl edytora) z nazwą języka i przyciskiem kopiowania.
class CodeBlock extends StatelessWidget {
  static const Color background = Color(0xFF282C34);

  final String code;
  final String? language;

  const CodeBlock({super.key, required this.code, this.language});

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
        content: Text("Code copied"),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ));
  }

  @override
  Widget build(BuildContext context) {
    const plainStyle = TextStyle(color: Color(0xFFABB2BF));
    final baseStyle = codeTextStyle.merge(plainStyle);
    final highlighted = CodeHighlighter.highlight(code, language, baseStyle);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(8)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            color: Colors.black.withValues(alpha: 0.25),
            padding: const EdgeInsets.only(left: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    language == null ? 'code' : CodeLanguages.labelFor(language!),
                    style: const TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: "Copy code",
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  color: Colors.white70,
                  onPressed: () => _copy(context),
                  icon: const Icon(Icons.copy_rounded),
                ),
              ],
            ),
          ),
          // Długie linie kodu przewijają się w poziomie zamiast łamać (wcięcia zostają czytelne)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Text.rich(highlighted ?? TextSpan(text: code, style: baseStyle), softWrap: false),
          ),
        ],
      ),
    );
  }
}
