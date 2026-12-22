import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'code_cards_dio_provider.dart';
import 'models/deck.dart';

final decksRepositoryProvider = Provider<DecksRepository>((ref) {
  return DecksRepository(ref.watch(codeCardsDioProvider));
});

/// Dostęp do `/api/v1/decks`. Błędy (DioException) lecą wyżej -
/// kontrolery tłumaczą je przez `ApiErrorHandler`.
class DecksRepository {
  static const _basePath = '/api/v1/decks';

  final Dio _dio;

  DecksRepository(this._dio);

  Future<List<Deck>> getDecks() async {
    final response = await _dio.get<List<dynamic>>(_basePath);
    return response.data!.map((json) => Deck.fromJson(json as Map<String, dynamic>)).toList();
  }

  Future<Deck> getDeck(int deckId) async {
    final response = await _dio.get<Map<String, dynamic>>('$_basePath/$deckId');
    return Deck.fromJson(response.data!);
  }

  Future<Deck> createDeck(DeckDraft draft) async {
    final response = await _dio.post<Map<String, dynamic>>(_basePath, data: draft.toJson());
    return Deck.fromJson(response.data!);
  }

  Future<Deck> updateDeck(int deckId, DeckDraft draft) async {
    final response = await _dio.patch<Map<String, dynamic>>('$_basePath/$deckId', data: draft.toJson());
    return Deck.fromJson(response.data!);
  }

  Future<void> deleteDeck(int deckId) async {
    await _dio.delete<void>('$_basePath/$deckId');
  }

  /// [previousId] - talia nad nową pozycją, [nextId] - talia pod nią.
  Future<Deck> reorderDeck(int deckId, {int? previousId, int? nextId}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '$_basePath/$deckId/reorder',
      data: {'prev_id': previousId, 'next_id': nextId},
    );
    return Deck.fromJson(response.data!);
  }
}
