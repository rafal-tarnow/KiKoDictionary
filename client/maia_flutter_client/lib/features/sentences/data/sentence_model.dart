import 'package:equatable/equatable.dart';

// Equatable pozwala porównywać obiekty po wartościach pól, a nie referencji w pamięci.
// To jak przeładowanie operatora == w C++.
class Sentence extends Equatable {
  final int id;
  final String originalText;
  final String translatedText;
  final String sourceLanguage;
  final String targetLanguage;
  // created_at przychodzi jako string, w prawdziwym projekcie parsujemy to na DateTime
  final String createdAt;
  // Ręczna kolejność na liście "My Sentences" (mniejsza = wyżej)
  final double position;
  // Termin kolejnej powtórki; null = zdanie jeszcze nie powtarzane.
  // Na liście społeczności zawsze null - serwer nie pokazuje cudzego postępu.
  final DateTime? dueAt;
  // Ile razy zdanie zostało zapomniane
  final int lapses;

  const Sentence({
    required this.id,
    required this.originalText,
    required this.translatedText,
    required this.sourceLanguage,
    required this.targetLanguage,
    required this.createdAt,
    this.position = 0,
    this.dueAt,
    this.lapses = 0,
  });

  /// Tryb nauki ukrywa tekst po angielsku. Zwykle jest to tłumaczenie (język docelowy 'en');
  /// tylko gdy angielski jest językiem źródłowym, ukrywamy oryginał.
  bool get hidesOriginalText => sourceLanguage == 'en' && targetLanguage != 'en';

  /// Tekst po angielsku - odpowiedź w trybie nauki (rozmyta na liście).
  String get englishText => hidesOriginalText ? originalText : translatedText;

  /// Język odpowiedzi - w nim jest odtwarzana wymowa.
  String get englishTextLanguage => hidesOriginalText ? sourceLanguage : targetLanguage;

  /// Jest co przeczytać na głos (głośnik, Player).
  bool get hasEnglishText => englishText.trim().isNotEmpty;

  /// Druga wersja językowa - pytanie w trybie nauki.
  String get promptText => hidesOriginalText ? translatedText : originalText;

  bool get isNew => dueAt == null;

  /// Zdanie bez oryginału albo bez tłumaczenia nie trafia do nauki (tak samo decyduje serwer).
  bool get canBeStudied => originalText.trim().isNotEmpty && translatedText.trim().isNotEmpty;

  factory Sentence.fromJson(Map<String, dynamic> json) {
    final dueAt = json['due_at'] as String?;
    return Sentence(
      id: json['id'] as int,
      // ================= [ZMIANA 2]: Mapowanie nowych kluczy z JSON =================
      originalText: json['original_text'] as String,
      translatedText: json['translated_text'] as String,
      sourceLanguage: json['source_language'] as String,
      targetLanguage: json['target_language'] as String,
      // ==============================================================================
      createdAt: json['created_at'] as String,
      // JSON może przysłać int (1000) albo double (1500.5); starsze odpowiedzi nie mają pola
      position: (json['position'] as num?)?.toDouble() ?? 0,
      dueAt: dueAt == null ? null : DateTime.parse(dueAt),
      lapses: json['lapses'] as int? ?? 0,
    );
  }

  @override
  List<Object?> get props => 
    [id, originalText, translatedText, sourceLanguage, targetLanguage, createdAt, position, dueAt, lapses];
}