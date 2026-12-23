/// Configuração de ambiente. Sobrescreva com
/// `--dart-define=API_BASE_URL=http://<ip>:3000`.
abstract final class Env {
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:3000',
  );
}
