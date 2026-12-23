/// Erros da camada de rede, já com mensagem em pt-BR para a UI.
sealed class ApiException implements Exception {
  const ApiException();

  String get userMessage;

  @override
  String toString() => '$runtimeType: $userMessage';
}

/// Sem conexão, timeout ou servidor inalcançável.
class NetworkException extends ApiException {
  const NetworkException();

  @override
  String get userMessage =>
      'Sem conexão com o servidor. Verifique sua conexão e tente de novo.';
}

/// Token ausente, inválido ou expirado.
class UnauthorizedException extends ApiException {
  const UnauthorizedException();

  @override
  String get userMessage => 'Sua sessão expirou. Entre de novo.';
}

/// Erro devolvido pela API (`{error:{code,message}}`) ou resposta inesperada.
class ServerException extends ApiException {
  const ServerException({
    required this.code,
    required this.message,
    required this.status,
  });

  final String code;
  final String message;
  final int status;

  @override
  String get userMessage =>
      message.trim().isEmpty ? 'Algo deu errado. Tente de novo.' : message;
}

/// Mensagem amigável para qualquer erro capturado em um `AsyncValue`.
String messageFor(Object error) => error is ApiException
    ? error.userMessage
    : 'Algo deu errado. Tente de novo.';

/// Desliga o retry automático do Riverpod 3: erros de rede são mostrados com
/// "Tentar de novo" (ação do usuário), sem repetir sozinhos em segundo plano.
Duration? noAutoRetry(int retryCount, Object error) => null;
