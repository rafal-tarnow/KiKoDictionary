import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_flutter_client/features/player/data/player_repository.dart';
import 'package:maia_flutter_client/features/player/data/player_settings.dart';

void main() {
  late List<RequestOptions> requests;
  late PlayerRepository repository;

  setUp(() {
    requests = [];
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        requests.add(options);
        handler.resolve(Response(
          requestOptions: options,
          statusCode: 200,
          data: {
            'sentences': <dynamic>[],
            'settings': {'speed_percent': 80, 'pause_seconds': 3, 'pause_auto': true, 'repeat': 'one'},
          },
        ));
      }));
    repository = PlayerRepository(dio);
  });

  test('ustawienia przychodzą razem z listą', () async {
    final player = await repository.getPlayer();
    expect(player.sentences, isEmpty);
    expect(player.settings, const PlayerSettings(
      repeat: PlayerRepeat.one,
      pauseSeconds: 3,
      isPauseAuto: true,
      speedPercent: 80,
    ));
  });

  test('zapis wysyła tylko zmienione ustawienia', () async {
    const from = PlayerSettings();
    await repository.updateSettings(from: from, to: from.copyWith(speedPercent: 70));
    expect(requests.single.method, 'PATCH');
    expect(requests.single.path, '/api/sentences/player/settings');
    expect(requests.single.data, {'speed_percent': 70});
    await repository.updateSettings(from: from, to: from.copyWith(isPauseAuto: true));
    expect(requests.last.data, {'pause_auto': true});
  });
}
