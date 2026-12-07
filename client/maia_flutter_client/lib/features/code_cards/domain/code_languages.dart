/// Języki dostępne w formularzu talii (domyślny język bloków kodu w edytorze).
/// `id` to identyfikator jak w Markdown (```python), `label` - nazwa w UI.
class CodeLanguage {
  final String id;
  final String label;

  const CodeLanguage(this.id, this.label);
}

abstract final class CodeLanguages {
  static const List<CodeLanguage> all = [
    CodeLanguage('python', 'Python'),
    CodeLanguage('dart', 'Dart'),
    CodeLanguage('javascript', 'JavaScript'),
    CodeLanguage('typescript', 'TypeScript'),
    CodeLanguage('java', 'Java'),
    CodeLanguage('kotlin', 'Kotlin'),
    CodeLanguage('c', 'C'),
    CodeLanguage('cpp', 'C++'),
    CodeLanguage('csharp', 'C#'),
    CodeLanguage('go', 'Go'),
    CodeLanguage('rust', 'Rust'),
    CodeLanguage('swift', 'Swift'),
    CodeLanguage('php', 'PHP'),
    CodeLanguage('ruby', 'Ruby'),
    CodeLanguage('sql', 'SQL'),
    CodeLanguage('bash', 'Bash'),
    CodeLanguage('powershell', 'PowerShell'),
    CodeLanguage('html', 'HTML / XML'),
    CodeLanguage('css', 'CSS'),
    CodeLanguage('json', 'JSON'),
    CodeLanguage('yaml', 'YAML'),
    CodeLanguage('dockerfile', 'Dockerfile'),
  ];

  /// Nazwa do wyświetlenia (np. nad blokiem kodu): znany język -> etykieta, inny -> tak jak wpisano.
  static String labelFor(String id) {
    final normalized = id.toLowerCase();
    for (final language in all) {
      if (language.id == normalized) return language.label;
    }
    return id;
  }
}
