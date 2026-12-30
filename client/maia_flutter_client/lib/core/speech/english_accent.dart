/// Akcent, którym aplikacja czyta angielski tekst. Zapisany w profilu użytkownika na serwerze.
enum EnglishAccent {
  american('en-US', 'American'),
  british('en-GB', 'British');

  /// Kod języka z odmianą - taki sam w API i w silnikach mowy.
  final String locale;
  final String label;

  const EnglishAccent(this.locale, this.label);

  /// Nieznana wartość albo starszy serwer bez tego pola = dotychczasowa wymowa.
  static EnglishAccent fromLocale(String? locale) =>
      values.firstWhere((accent) => accent.locale == locale, orElse: () => american);
}
