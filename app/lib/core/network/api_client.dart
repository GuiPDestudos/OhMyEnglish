import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/env.dart';
import '../storage/token_storage.dart';
import 'api_exception.dart';

typedef Json = Map<String, dynamic>;

/// Cliente HTTP fino sobre o Dio: injeta o Bearer e traduz erros para
/// [ApiException].
class ApiClient {
  ApiClient(this._dio, this._storage, {this.onUnauthorized}) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _storage.read();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
      ),
    );
  }

  final Dio _dio;
  final TokenStorage _storage;
  final void Function()? onUnauthorized;

  Future<Json> get(String path, {Map<String, dynamic>? query}) =>
      _send(() => _dio.get<Object?>(path, queryParameters: query));

  Future<Json> post(String path, [Object? body]) =>
      _send(() => _dio.post<Object?>(path, data: body));

  Future<Json> patch(String path, [Object? body]) =>
      _send(() => _dio.patch<Object?>(path, data: body));

  Future<Json> _send(Future<Response<Object?>> Function() call) async {
    try {
      final res = await call();
      final data = res.data;
      if (data is Json) return data;
      throw ServerException(
        code: 'BAD_RESPONSE',
        message: 'Resposta inesperada do servidor.',
        status: res.statusCode ?? 0,
      );
    } on DioException catch (e) {
      throw await _map(e);
    }
  }

  Future<ApiException> _map(DioException e) async {
    final res = e.response;
    if (res == null) return const NetworkException();

    String code = 'HTTP_${res.statusCode}';
    String message = '';
    final data = res.data;
    if (data is Map && data['error'] is Map) {
      final err = data['error'] as Map;
      code = err['code']?.toString() ?? code;
      message = err['message']?.toString() ?? '';
    }

    // 401 de credenciais erradas no login não é sessão expirada.
    if (res.statusCode == 401 && code != 'INVALID_CREDENTIALS') {
      await _storage.clear();
      onUnauthorized?.call();
      return const UnauthorizedException();
    }
    return ServerException(
      code: code,
      message: message.isEmpty && (res.statusCode ?? 0) >= 500
          ? 'O servidor teve um problema. Tente de novo em instantes.'
          : message,
      status: res.statusCode ?? 0,
    );
  }
}

/// Contador incrementado a cada 401 recebido (sessão expirada). O
/// `AuthController` escuta e leva o usuário ao login.
class SessionExpiredNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void notify() => state++;
}

final sessionExpiredProvider =
    NotifierProvider<SessionExpiredNotifier, int>(SessionExpiredNotifier.new);

final apiClientProvider = Provider<ApiClient>((ref) {
  final dio = Dio(
    BaseOptions(
      baseUrl: Env.apiBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      // No plano grátis do Render o servidor dorme e leva cerca de 1 min para acordar.
      receiveTimeout: const Duration(seconds: 90),
      sendTimeout: const Duration(seconds: 10),
      headers: {'Accept': 'application/json'},
    ),
  );
  return ApiClient(
    dio,
    ref.watch(tokenStorageProvider),
    onUnauthorized: () => ref.read(sessionExpiredProvider.notifier).notify(),
  );
});
