import 'package:equatable/equatable.dart';

/// Fiszka: pytanie i odpowiedź w Markdown + stan algorytmu powtórek (SM-2).
class CodeCard extends Equatable {
  final int id;
  final int deckId;
  final String question;
  final String answer;
  final double position;

  /// Termin kolejnej powtórki (`null` = karta nowa).
  final DateTime? dueAt;
  final double intervalDays;
  final double easeFactor;
  final int repetitions;
  final int lapses;
  final DateTime? lastReviewedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  const CodeCard({
    required this.id,
    required this.deckId,
    required this.question,
    required this.answer,
    required this.position,
    required this.dueAt,
    required this.intervalDays,
    required this.easeFactor,
    required this.repetitions,
    required this.lapses,
    required this.lastReviewedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isNew => dueAt == null;

  bool isDue(DateTime now) => dueAt != null && !dueAt!.isAfter(now);

  /// Ta sama karta (i postęp nauki) z nową treścią.
  CodeCard withContent(CardDraft draft) {
    return CodeCard(
      id: id,
      deckId: deckId,
      question: draft.question,
      answer: draft.answer,
      position: position,
      dueAt: dueAt,
      intervalDays: intervalDays,
      easeFactor: easeFactor,
      repetitions: repetitions,
      lapses: lapses,
      lastReviewedAt: lastReviewedAt,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  factory CodeCard.fromJson(Map<String, dynamic> json) {
    DateTime? optionalDate(String key) {
      final value = json[key] as String?;
      return value == null ? null : DateTime.parse(value);
    }

    return CodeCard(
      id: json['id'] as int,
      deckId: json['deck_id'] as int,
      question: json['question'] as String,
      answer: json['answer'] as String,
      position: (json['position'] as num).toDouble(),
      dueAt: optionalDate('due_at'),
      intervalDays: (json['interval_days'] as num? ?? 0).toDouble(),
      easeFactor: (json['ease_factor'] as num? ?? 2.5).toDouble(),
      repetitions: json['repetitions'] as int? ?? 0,
      lapses: json['lapses'] as int? ?? 0,
      lastReviewedAt: optionalDate('last_reviewed_at'),
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  @override
  List<Object?> get props => [
        id,
        deckId,
        question,
        answer,
        position,
        dueAt,
        intervalDays,
        easeFactor,
        repetitions,
        lapses,
        lastReviewedAt,
        createdAt,
        updatedAt,
      ];
}

/// Treść karty z edytora (tworzenie i edycja).
class CardDraft extends Equatable {
  final String question;
  final String answer;

  const CardDraft({required this.question, required this.answer});

  Map<String, dynamic> toJson() => {'question': question, 'answer': answer};

  @override
  List<Object?> get props => [question, answer];
}
