import 'package:equatable/equatable.dart';
import '../../../../core/spaced_repetition/review_models.dart';
import 'code_card.dart';

/// Karta w sesji nauki razem z podglądem odstępów.
class ReviewItem extends Equatable implements ReviewEntry {
  final CodeCard card;
  @override
  final IntervalPreview nextIntervals;

  const ReviewItem({required this.card, required this.nextIntervals});

  @override
  int get id => card.id;

  @override
  bool get isNew => card.isNew;

  factory ReviewItem.fromJson(Map<String, dynamic> json) {
    return ReviewItem(
      card: CodeCard.fromJson(json['card'] as Map<String, dynamic>),
      nextIntervals: IntervalPreview.fromJson(json['next_intervals'] as Map<String, dynamic>),
    );
  }

  @override
  List<Object?> get props => [card, nextIntervals];
}

/// Paczka kart do nauki: najpierw zaległe powtórki, potem nowe karty.
class ReviewBatch extends Equatable {
  final int deckId;

  /// Wszystkie zaległe / nowe karty talii (nie tylko w tej paczce).
  final int dueCount;
  final int newCount;
  final List<ReviewItem> items;

  const ReviewBatch({
    required this.deckId,
    required this.dueCount,
    required this.newCount,
    required this.items,
  });

  factory ReviewBatch.fromJson(Map<String, dynamic> json) {
    return ReviewBatch(
      deckId: json['deck_id'] as int,
      dueCount: json['due_count'] as int? ?? 0,
      newCount: json['new_count'] as int? ?? 0,
      items: (json['cards'] as List<dynamic>)
          .map((item) => ReviewItem.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  @override
  List<Object?> get props => [deckId, dueCount, newCount, items];
}
