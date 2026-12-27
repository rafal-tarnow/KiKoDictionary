import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_flutter_client/core/network/auth_interceptor_provider.dart';
import 'package:maia_flutter_client/features/auth/data/models/auth_token.dart';
import 'package:maia_flutter_client/features/auth/data/token_storage.dart';
import 'package:maia_flutter_client/features/auth/presentation/controllers/auth_controller.dart';

import '../routing/routing_fakes.dart';

class _MemoryStorage extends TokenStorage {
  AuthToken? token;

  _MemoryStorage(this.token);

  @override
  Future<AuthToken?> getToken() async => token;

  @override
  Future<void> saveToken(AuthToken value) async => token = value;

  @override
  Future<void> clearToken() async => token = null;
}

class _Adapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _Adapter(this.handler);

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body, Future<void>? cancel) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int status, [Object body = const {}]) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

Future<ResponseBody> _offline(RequestOptions options) =>
    throw DioException.connectionError(requestOptions: options, reason: 'offline');

/// Serwis przyjmuje tylko token "fresh", a serwer logowania wydaje go przy odświeżeniu.
class _Harness {
  final storage = _MemoryStorage(AuthToken(accessToken: 'expired', refreshToken: 'r1'));
  final auth = FakeAuthController(loggedIn: true);
  int refreshCalls = 0;
  late final Dio dio;

  Future<ResponseBody> Function(RequestOptions) onRefresh =
      (_) async => _json(200, {'access_token': 'fresh', 'refresh_token': 'r2'});
  Future<ResponseBody> Function(RequestOptions) onAuthorized = (_) async => _json(200, {'ok': true});

  _Harness() {
    final container = ProviderContainer(overrides: [
      authControllerProvider.overrideWith((ref) => auth),
      authInterceptorProvider.overrideWith((ref) => AuthInterceptor(
            storage,
            ref,
            refreshDio: _dio((options) {
              refreshCalls++;
              return onRefresh(options);
            }),
            retryDio: _dio(_service),
          )),
    ]);
    addTearDown(container.dispose);
    dio = _dio(_service)..interceptors.add(container.read(authInterceptorProvider));
  }

  Dio _dio(Future<ResponseBody> Function(RequestOptions) handler) =>
      Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = _Adapter(handler);

  Future<ResponseBody> _service(RequestOptions options) async =>
      options.headers['Authorization'] == 'Bearer fresh' ? onAuthorized(options) : _json(401);

  bool get loggedIn => auth.state.isAuthenticated;

  Future<int?> failingStatus(String path) async {
    try {
      await dio.get(path);
    } on DioException catch (e) {
      return e.response?.statusCode;
    }
    fail('Zapytanie miało się nie udać');
  }
}

void main() {
  test('wygasły token jest odświeżany, a zapytanie ponawiane', () async {
    final h = _Harness();
    expect((await h.dio.get('/data')).statusCode, 200);
    expect(h.storage.token?.refreshToken, 'r2');
    expect(h.loggedIn, isTrue);
  });

  test('kilka zapytań naraz odświeża token tylko raz', () async {
    final h = _Harness();
    final responses = await Future.wait([for (var i = 0; i < 4; i++) h.dio.get('/data/$i')]);
    expect(responses.map((r) => r.statusCode), everyElement(200));
    expect(h.refreshCalls, 1);
  });

  test('brak internetu przy odświeżaniu nie wylogowuje', () async {
    final h = _Harness()..onRefresh = _offline;
    expect(await h.failingStatus('/data'), isNull);
    expect(h.loggedIn, isTrue);
    expect(h.storage.token?.refreshToken, 'r1');
  });

  test('awaria serwera logowania (503) nie wylogowuje', () async {
    final h = _Harness()..onRefresh = (_) async => _json(503);
    expect(await h.failingStatus('/data'), 503);
    expect(h.loggedIn, isTrue);
    expect(h.storage.token?.refreshToken, 'r1');
  });

  test('błąd ponowionego zapytania trafia do UI i nie wylogowuje', () async {
    final h = _Harness()..onAuthorized = (_) async => _json(404);
    expect(await h.failingStatus('/data'), 404);
    expect(h.loggedIn, isTrue);
    expect(h.storage.token?.refreshToken, 'r2');
  });

  test('odrzucony refresh token kończy sesję, a kolejka nie wysyła go ponownie', () async {
    final h = _Harness()..onRefresh = (_) async => _json(401);
    final statuses = await Future.wait([for (var i = 0; i < 3; i++) h.failingStatus('/data/$i')]);
    expect(statuses, everyElement(401));
    expect(h.refreshCalls, 1);
    expect(h.loggedIn, isFalse);
    expect(h.storage.token, isNull);
  });

  test('nowszy token zapisany przez inną kartę ratuje sesję', () async {
    final h = _Harness();
    h.onRefresh = (_) async {
      h.storage.token = AuthToken(accessToken: 'fresh', refreshToken: 'r-other');
      return _json(401);
    };
    expect((await h.dio.get('/data')).statusCode, 200);
    expect(h.storage.token?.refreshToken, 'r-other');
    expect(h.loggedIn, isTrue);
  });

  test('złe hasło (401 z logowania) nie uruchamia odświeżania', () async {
    final h = _Harness();
    expect(await h.failingStatus('/api/v1/auth/login'), 401);
    expect(h.refreshCalls, 0);
    expect(h.storage.token?.refreshToken, 'r1');
  });
}
