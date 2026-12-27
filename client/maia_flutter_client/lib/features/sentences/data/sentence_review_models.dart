import 'package:equatable/equatable.dart';
import '../../../core/spaced_repetition/review_models.dart';
import 'sentence_model.dart';

/// Zdanie w sesji nauki razem z podglądem odstępów.
class SentenceReviewItem extends Equatable implements ReviewEntry {
  final Sentence sentence;
  @override
  final IntervalPreview nextIntervals;

  const SentenceReviewItem({required this.sentence, required this.nextIntervals});

  @override
  int get id => sentence.id;

  @override
  bool get isNew => sentence.isNew;

  factory SentenceReviewItem.fromJson(Map<String, dynamic> json) {
    return SentenceReviewItem(
      sentence: Sentence.fromJson(json['sentence'] as Map<String, dynamic>),
      nextIntervals: IntervalPreview.fromJson(json['next_intervals'] as Map<String, dynamic>),
    );
  }

  @override
  List<Object?> get props => [sentence, nextIntervals];
}

/// Liczniki nauki wszystkich zdań użytkownika (liczy je serwer, nie widoczna strona).
class SentenceReviewStats extends Equatable {
  final int total;
  final int dueCount;
  final int newCount;

  /// Najbliższa powtórka w przyszłości.
  final DateTime? nextDueAt;

  const SentenceReviewStats({required this.total, required this.dueCount, required this.newCount, this.nextDueAt});

  int get toStudyCount => dueCount + newCount;

  factory SentenceReviewStats.fromJson(Map<String, dynamic> json) {
    final nextDueAt = json['next_due_at'] as String?;
    return SentenceReviewStats(
      total: json['total'] as int,
      dueCount: json['due_count'] as int,
      newCount: json['new_count'] as int,
      nextDueAt: nextDueAt == null ? null : DateTime.parse(nextDueAt),
    );
  }

  @override
  List<Object?> get props => [total, dueCount, newCount, nextDueAt];
}
