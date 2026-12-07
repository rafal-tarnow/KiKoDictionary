import 'package:equatable/equatable.dart';
import 'code_card.dart';

/// Ocena po odsłonięciu odpowiedzi (jak w Anki).
enum ReviewRating {
  again('again', 'Again'),
  hard('hard', 'Hard'),
  good('good', 'Good'),
  easy('easy', 'Easy');

  final String apiValue;
  final String label;

  const ReviewRating(this.apiValue, this.label);
}

/// Za ile karta wróci po każdej z ocen - podpisy przycisków.
class IntervalPreview extends Equatable {
  final Map<ReviewRating, Duration> intervals;

  const IntervalPreview(this.intervals);

  Duration? operator [](ReviewRating rating) => intervals[rating];

  factory IntervalPreview.fromJson(Map<String, dynamic> json) {
    return IntervalPreview({
      for (final rating in ReviewRating.values)
        if (json[rating.apiValue] case final int seconds) rating: Duration(seconds: seconds),
    });
  }

  @override
  List<Object?> get props => [intervals];
}

/// Karta w sesji nauki razem z podglądem odstępów.
class ReviewItem extends Equatable {
  final CodeCard card;
  final IntervalPreview nextIntervals;

  const ReviewItem({required this.card, required this.nextIntervals});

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
