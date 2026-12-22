import 'package:equatable/equatable.dart';
import 'code_card.dart';

/// Jedna strona kart talii (najnowsze na górze) - format jak w serwisie zdań.
class CardsPage extends Equatable {
  final List<CodeCard> cards;
  final int totalPages;

  const CardsPage({required this.cards, required this.totalPages});

  factory CardsPage.fromJson(Map<String, dynamic> json) {
    return CardsPage(
      cards: (json['data'] as List<dynamic>).map((card) => CodeCard.fromJson(card as Map<String, dynamic>)).toList(),
      totalPages: json['total_pages'] as int,
    );
  }

  @override
  List<Object?> get props => [cards, totalPages];
}
