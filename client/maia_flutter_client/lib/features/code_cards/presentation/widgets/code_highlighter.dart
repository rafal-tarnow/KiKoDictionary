import 'package:flutter/painting.dart';
import 'package:re_highlight/languages/bash.dart';
import 'package:re_highlight/languages/c.dart';
import 'package:re_highlight/languages/cpp.dart';
import 'package:re_highlight/languages/csharp.dart';
import 'package:re_highlight/languages/css.dart';
import 'package:re_highlight/languages/dart.dart';
import 'package:re_highlight/languages/dockerfile.dart';
import 'package:re_highlight/languages/go.dart';
import 'package:re_highlight/languages/java.dart';
import 'package:re_highlight/languages/javascript.dart';
import 'package:re_highlight/languages/json.dart';
import 'package:re_highlight/languages/kotlin.dart';
import 'package:re_highlight/languages/markdown.dart';
import 'package:re_highlight/languages/php.dart';
import 'package:re_highlight/languages/powershell.dart';
import 'package:re_highlight/languages/python.dart';
import 'package:re_highlight/languages/ruby.dart';
import 'package:re_highlight/languages/rust.dart';
import 'package:re_highlight/languages/scss.dart';
import 'package:re_highlight/languages/shell.dart';
import 'package:re_highlight/languages/sql.dart';
import 'package:re_highlight/languages/swift.dart';
import 'package:re_highlight/languages/typescript.dart';
import 'package:re_highlight/languages/xml.dart';
import 'package:re_highlight/languages/yaml.dart';
import 'package:re_highlight/re_highlight.dart';
import 'package:re_highlight/styles/atom-one-dark.dart';

/// Kolorowanie składni bloków kodu (port highlight.js, czysty Dart - działa też na web).
///
/// Rejestrujemy tylko popularne języki (a nie wszystkie ~190), żeby nie powiększać
/// aplikacji. Aliasy (`py`, `js`, `ts`, `c++`, `cs`, `sh`, `yml`, `html`...) dochodzą
/// automatycznie z definicji gramatyk.
abstract final class CodeHighlighter {
  static const Map<String, TextStyle> theme = atomOneDarkTheme;

  static final Highlight _highlight = Highlight()
    ..registerLanguages({
      'bash': langBash,
      'c': langC,
      'cpp': langCpp,
      'csharp': langCsharp,
      'css': langCss,
      'dart': langDart,
      'dockerfile': langDockerfile,
      'go': langGo,
      'java': langJava,
      'javascript': langJavascript,
      'json': langJson,
      'kotlin': langKotlin,
      'markdown': langMarkdown,
      'php': langPhp,
      'powershell': langPowershell,
      'python': langPython,
      'ruby': langRuby,
      'rust': langRust,
      'scss': langScss,
      'shell': langShell,
      'sql': langSql,
      'swift': langSwift,
      'typescript': langTypescript,
      'xml': langXml,
      'yaml': langYaml,
    });

  /// Kolorowany kod albo `null`, gdy język jest nieznany / pusty (wtedy zwykły tekst).
  static TextSpan? highlight(String code, String? language, TextStyle baseStyle) {
    if (language == null || language.isEmpty) return null;
    try {
      final result = _highlight.highlight(code: code, language: language.toLowerCase());
      final renderer = TextSpanRenderer(baseStyle, theme);
      result.render(renderer);
      return renderer.span;
    } catch (_) {
      // Nieznany język albo błąd gramatyki - pokażemy kod bez kolorów
      return null;
    }
  }
}
