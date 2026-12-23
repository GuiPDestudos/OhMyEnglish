import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ohmyenglish/core/network/api_client.dart';
import 'package:ohmyenglish/core/network/api_exception.dart';
import 'package:ohmyenglish/core/storage/token_storage.dart';

class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);
  final ResponseBody Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody json(int status, Object body) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );

class MemoryStorage implements TokenStorage {
  MemoryStorage([this.token]);
  String? token;
  int clears = 0;

  @override
  Future<void> clear() async {
    token = null;
    clears++;
  }

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String value) async => token = value;
}

void main() {
  late FakeAdapter adapter;
  late MemoryStorage storage;
  late int unauthorizedCalls;

  ApiClient build(ResponseBody Function(RequestOptions) handler) {
    adapter = FakeAdapter(handler);
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..httpClientAdapter = adapter;
    return ApiClient(dio, storage, onUnauthorized: () => unauthorizedCalls++);
  }

  setUp(() {
    storage = MemoryStorage('tok123');
    unauthorizedCalls = 0;
  });

  test('adiciona o header Bearer quando há token', () async {
    final api = build((_) => json(200, {'ok': true}));
    final res = await api.get('/me');
    expect(res['ok'], true);
    expect(adapter.requests.single.headers['Authorization'], 'Bearer tok123');
  });

  test('não envia Authorization sem token', () async {
    storage.token = null;
    final api = build((_) => json(200, {'ok': true}));
    await api.get('/health');
    expect(adapter.requests.single.headers.containsKey('Authorization'), false);
  });

  test('envia query e body', () async {
    final api = build((_) => json(200, {'ok': true}));
    await api.get('/images', query: {'q': 'coffee'});
    await api.post('/auth/login', {'email': 'a@b.co'});
    expect(adapter.requests[0].queryParameters['q'], 'coffee');
    expect(adapter.requests[1].data, {'email': 'a@b.co'});
    expect(adapter.requests[1].method, 'POST');
  });

  test('401 limpa o storage, avisa e lança UnauthorizedException', () async {
    final api = build((_) => json(401, {
          'error': {'code': 'UNAUTHORIZED', 'message': 'x'},
        }));
    await expectLater(api.get('/me'), throwsA(isA<UnauthorizedException>()));
    expect(storage.clears, 1);
    expect(storage.token, isNull);
    expect(unauthorizedCalls, 1);
  });

  test('erro do corpo vira ServerException com code', () async {
    final api = build((_) => json(409, {
          'error': {'code': 'EMAIL_TAKEN', 'message': 'x'},
        }));
    try {
      await api.post('/auth/register', {});
      fail('deveria lançar');
    } on ServerException catch (e) {
      expect(e.code, 'EMAIL_TAKEN');
      expect(e.status, 409);
      expect(e.userMessage, 'x');
    }
  });

  test('corpo inesperado em 500 vira ServerException genérica', () async {
    final api = build((_) => ResponseBody.fromString('<html>', 500));
    try {
      await api.get('/me');
      fail('deveria lançar');
    } on ServerException catch (e) {
      expect(e.status, 500);
      expect(e.userMessage, isNotEmpty);
    }
  });

  test('erro de conexão vira NetworkException em pt-BR', () async {
    final api = build((o) => throw DioException.connectionError(
          requestOptions: o,
          reason: 'sem rede',
        ));
    try {
      await api.get('/me');
      fail('deveria lançar');
    } on NetworkException catch (e) {
      expect(e.userMessage, contains('conexão'));
    }
  });

  test('timeout vira NetworkException', () async {
    final api = build((o) => throw DioException.connectionTimeout(
          requestOptions: o,
          timeout: const Duration(seconds: 10),
        ));
    await expectLater(api.get('/me'), throwsA(isA<NetworkException>()));
  });

  test('resposta 2xx não-objeto vira ServerException', () async {
    final api = build((_) => json(200, [1, 2]));
    await expectLater(api.get('/x'), throwsA(isA<ServerException>()));
  });
}
