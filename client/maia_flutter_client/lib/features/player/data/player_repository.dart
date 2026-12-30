import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_provider.dart';
import '../../sentences/data/sentence_model.dart';
import 'player_settings.dart';

final playerRepositoryProvider = Provider<PlayerRepository>((ref) => PlayerRepository(ref.watch(dioProvider)));

/// Lista i ustawienia Playera na serwerze (wspólne dla wszystkich urządzeń użytkownika).
class PlayerRepository {
  final Dio _dio;

  PlayerRepository(this._dio);

  static const _path = '/api/sentences/player';

  List<Sentence> _parse(Response<dynamic> response) =>
      [for (final json in response.data['sentences'] as List) Sentence.fromJson(json as Map<String, dynamic>)];

  Future<({List<Sentence> sentences, PlayerSettings settings})> getPlayer() async {
    final response = await _dio.get(_path);
    return (
      sentences: _parse(response),
      settings: PlayerSettings.fromJson(response.data['settings'] as Map<String, dynamic>),
    );
  }

  /// Wysyła tylko różnice, żeby nie nadpisać reszty ustawień zmienionych na innym urządzeniu.
  Future<void> updateSettings({required PlayerSettings from, required PlayerSettings to}) {
    final previous = from.toJson();
    return _dio.patch('$_path/settings', data: {
      for (final MapEntry(:key, :value) in to.toJson().entries)
        if (previous[key] != value) key: value,
    });
  }

  /// Na koniec listy. `false`, gdy zdanie już na niej jest.
  Future<bool> add(int sentenceId) async => (await _dio.put('$_path/$sentenceId')).data['added'] as bool;

  Future<void> remove(int sentenceId) => _dio.delete('$_path/$sentenceId');

  Future<List<Sentence>> reorder(int sentenceId, {int? previousId, int? nextId}) async =>
      _parse(await _dio.post('$_path/$sentenceId/reorder', data: {'prev_id': previousId, 'next_id': nextId}));
}
