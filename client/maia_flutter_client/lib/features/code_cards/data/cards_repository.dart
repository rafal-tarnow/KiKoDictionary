import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'code_cards_dio_provider.dart';
import 'models/code_card.dart';
import 'models/review.dart';

final cardsRepositoryProvider = Provider<CardsRepository>((ref) {
  return CardsRepository(ref.watch(codeCardsDioProvider));
});

/// Dostęp do kart talii (`/api/v1/decks/{deckId}/cards`) i sesji nauki (`/review`).
class CardsRepository {
  final Dio _dio;

  CardsRepository(this._dio);

  static String _deckPath(int deckId) => '/api/v1/decks/$deckId';
  static String _cardsPath(int deckId) => '${_deckPath(deckId)}/cards';

  Future<List<CodeCard>> getCards(int deckId) async {
    final response = await _dio.get<List<dynamic>>(_cardsPath(deckId));
    return response.data!.map((json) => CodeCard.fromJson(json as Map<String, dynamic>)).toList();
  }

  Future<CodeCard> createCard(int deckId, CardDraft draft, {bool atTop = false}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _cardsPath(deckId),
      data: {...draft.toJson(), 'at_top': atTop},
    );
    return CodeCard.fromJson(response.data!);
  }

  Future<CodeCard> updateCard(int deckId, int cardId, CardDraft draft) async {
    final response = await _dio.patch<Map<String, dynamic>>(
      '${_cardsPath(deckId)}/$cardId',
      data: draft.toJson(),
    );
    return CodeCard.fromJson(response.data!);
  }

  Future<void> deleteCard(int deckId, int cardId) async {
    await _dio.delete<void>('${_cardsPath(deckId)}/$cardId');
  }

  /// [previousId] - karta nad nową pozycją, [nextId] - karta pod nią.
  Future<CodeCard> reorderCard(int deckId, int cardId, {int? previousId, int? nextId}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '${_cardsPath(deckId)}/$cardId/reorder',
      data: {'prev_id': previousId, 'next_id': nextId},
    );
    return CodeCard.fromJson(response.data!);
  }

  Future<CodeCard> moveToTop(int deckId, int cardId) => _cardAction(deckId, cardId, 'move-to-top');

  Future<CodeCard> moveToBottom(int deckId, int cardId) => _cardAction(deckId, cardId, 'move-to-bottom');

  /// Karta znów jest "nowa" - algorytm powtórek zaczyna od zera.
  Future<CodeCard> resetProgress(int deckId, int cardId) => _cardAction(deckId, cardId, 'reset-progress');

  /// Karty do nauki teraz: najpierw zaległe, potem nowe.
  Future<ReviewBatch> getReviewBatch(int deckId, {int limit = 20}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '${_deckPath(deckId)}/review',
      queryParameters: {'limit': limit},
    );
    return ReviewBatch.fromJson(response.data!);
  }

  Future<ReviewItem> reviewCard(int deckId, int cardId, ReviewRating rating) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '${_cardsPath(deckId)}/$cardId/review',
      data: {'rating': rating.apiValue},
    );
    return ReviewItem.fromJson(response.data!);
  }

  Future<CodeCard> _cardAction(int deckId, int cardId, String action) async {
    final response = await _dio.post<Map<String, dynamic>>('${_cardsPath(deckId)}/$cardId/$action');
    return CodeCard.fromJson(response.data!);
  }
}
