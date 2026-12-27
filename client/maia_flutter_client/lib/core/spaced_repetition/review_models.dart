import 'package:equatable/equatable.dart';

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

/// Za ile element wróci po każdej z ocen - podpisy przycisków.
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

/// Element sesji nauki: fiszka (Code Cards) albo zdanie (My Sentences).
abstract interface class ReviewEntry {
  int get id;

  /// Jeszcze nigdy nie powtarzany.
  bool get isNew;

  IntervalPreview get nextIntervals;
}
