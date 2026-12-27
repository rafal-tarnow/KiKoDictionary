import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/auth/data/token_storage.dart';
import '../../features/auth/presentation/controllers/auth_controller.dart';
import '../../features/auth/data/models/auth_token.dart';
import '../config/api_config.dart';

final authInterceptorProvider = Provider<Interceptor>((ref) {
  final storage = ref.watch(tokenStorageProvider);
  return AuthInterceptor(storage, ref);
});

// ZMIANA: Używamy QueuedInterceptor. Blokuje on inne zapytania, 
// dopóki odświeżanie tokena się nie zakończy.
class AuthInterceptor extends QueuedInterceptor {
  final TokenStorage _storage;
  final Ref _ref;

  // Czyste instancje Dio: do odświeżania tokenów i do ponawiania zapytań.
  // Nie mają podpiętych interceptorów, więc omijają nieskończone pętle.
  final Dio _refreshDio;
  final Dio _retryDio;

  AuthInterceptor(this._storage, this._ref, {Dio? refreshDio, Dio? retryDio})
      : _refreshDio = refreshDio ??
            Dio(BaseOptions(
              baseUrl: ApiConfig.authBaseUrl,
              connectTimeout: ApiConfig.connectTimeout,
              receiveTimeout: ApiConfig.receiveTimeout,
            )),
        _retryDio = retryDio ?? Dio();

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    // 1. Pobierz obecny token z pamięci urządzenia
    final token = await _storage.getToken();

    // 2. Jeśli istnieje, dodaj go do nagłówka
    if (token != null) {
      options.headers['Authorization'] = 'Bearer ${token.accessToken}';
    }

    return handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    // Interesuje nas tylko 401 (wygasły token). Wyjątek: 401 z samego serwisu logowania
    // oznacza złe hasło, a nie wygasłą sesję.
    final options = err.requestOptions;
    if (err.response?.statusCode != 401 || options.path.startsWith('/api/v1/auth/')) {
      return handler.next(err);
    }

    final AuthToken? token;
    try {
      token = await _validToken(rejectedHeader: options.headers['Authorization']);
    } catch (refreshError) {
      // Odświeżenie się nie udało, ale serwer nie odrzucił sesji (brak internetu, timeout, 5xx).
      // Tokeny zostają - następne zapytanie spróbuje ponownie.
      return handler.next(refreshError is DioException ? refreshError : err);
    }

    if (token == null) {
      _forceLogout();
      return handler.next(err);
    }

    // Ponawiamy oryginalne zapytanie (adres, body, parametry) z nowym tokenem.
    // Jego ewentualny błąd to zwykły błąd dla UI, a nie powód do wylogowania.
    options.headers['Authorization'] = 'Bearer ${token.accessToken}';
    try {
      return handler.resolve(await _retryDio.fetch(options));
    } on DioException catch (retryError) {
      return handler.next(retryError);
    }
  }

  /// Token, którym można ponowić zapytanie, albo null, gdy trzeba zalogować się od nowa.
  /// Rzuca wyjątek, gdy nie udało się tego ustalić (np. brak internetu).
  Future<AuthToken?> _validToken({required Object? rejectedHeader}) async {
    final token = await _storage.getToken();
    if (token == null || token.refreshToken.isEmpty) return null;

    // Token odświeżyło już wcześniejsze zapytanie z kolejki albo inna karta przeglądarki
    if (rejectedHeader != 'Bearer ${token.accessToken}') return token;

    try {
      final response = await _refreshDio.post(
        '/api/v1/auth/refresh',
        data: {'refresh_token': token.refreshToken},
      );
      final newToken = AuthToken.fromJson(response.data);
      await _storage.saveToken(newToken);
      return newToken;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      // Tylko 401 i 403 oznaczają, że serwer naprawdę zakończył sesję
      if (status != 401 && status != 403) rethrow;

      // Inna karta mogła w tym czasie zapisać nowszy token
      final current = await _storage.getToken();
      if (current != null && current.refreshToken != token.refreshToken) return current;

      // Czyścimy od razu, żeby kolejne zapytania z kolejki nie wysyłały odrzuconego tokena
      await _storage.clearToken();
      return null;
    }
  }

  // Bez await: czekanie na sieć w tym miejscu zablokowałoby kolejkę interceptora
  void _forceLogout() {
    _ref.read(authControllerProvider.notifier).logout();
  }
}
