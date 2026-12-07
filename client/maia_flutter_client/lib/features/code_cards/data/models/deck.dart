import 'package:equatable/equatable.dart';

/// Talia fiszek (np. "Python - basics").
class Deck extends Equatable {
  final int id;
  final String name;
  final String? description;

  /// Kolor w formacie `#RRGGBB` (tak jak w API).
  final String color;

  /// Domyślny język bloków kodu wstawianych w edytorze (np. `python`).
  final String? codeLanguage;
  final double position;
  final int cardCount;

  /// Karty już powtarzane, których termin minął.
  final int dueCount;

  /// Karty jeszcze nigdy nie powtarzane.
  final int newCount;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Deck({
    required this.id,
    required this.name,
    required this.description,
    required this.color,
    required this.codeLanguage,
    required this.position,
    required this.cardCount,
    required this.dueCount,
    required this.newCount,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Ile kart można teraz uczyć (zaległe + nowe).
  int get toStudyCount => dueCount + newCount;

  factory Deck.fromJson(Map<String, dynamic> json) {
    return Deck(
      id: json['id'] as int,
      name: json['name'] as String,
      description: json['description'] as String?,
      color: json['color'] as String,
      codeLanguage: json['code_language'] as String?,
      // JSON może przysłać int (1000) albo double (1000.5)
      position: (json['position'] as num).toDouble(),
      cardCount: json['card_count'] as int? ?? 0,
      dueCount: json['due_count'] as int? ?? 0,
      newCount: json['new_count'] as int? ?? 0,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Deck copyWith({int? cardCount, int? dueCount, int? newCount}) {
    return Deck(
      id: id,
      name: name,
      description: description,
      color: color,
      codeLanguage: codeLanguage,
      position: position,
      cardCount: cardCount ?? this.cardCount,
      dueCount: dueCount ?? this.dueCount,
      newCount: newCount ?? this.newCount,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        name,
        description,
        color,
        codeLanguage,
        position,
        cardCount,
        dueCount,
        newCount,
        createdAt,
        updatedAt,
      ];
}

/// Dane z formularza talii (tworzenie i edycja).
class DeckDraft extends Equatable {
  final String name;
  final String? description;
  final String color;
  final String? codeLanguage;

  const DeckDraft({required this.name, this.description, required this.color, this.codeLanguage});

  /// Wysyłamy wszystkie pola - `null` czyści wartość po stronie API.
  Map<String, dynamic> toJson() => {
        'name': name,
        'description': description,
        'color': color,
        'code_language': codeLanguage,
      };

  @override
  List<Object?> get props => [name, description, color, codeLanguage];
}
