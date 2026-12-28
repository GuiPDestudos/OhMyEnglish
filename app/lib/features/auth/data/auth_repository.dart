import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/storage/token_storage.dart';
import '../domain/user.dart';

class AuthRepository {
  AuthRepository(this._api, this._storage);

  final ApiClient _api;
  final TokenStorage _storage;

  Future<bool> hasToken() async => (await _storage.read())?.isNotEmpty ?? false;

  Future<User> login(String email, String password) async {
    final res = await _api.post('/auth/login', {
      'email': email.trim(),
      'password': password,
    });
    return _saveSession(res);
  }

  Future<User> register(String name, String email, String password) async {
    final res = await _api.post('/auth/register', {
      'name': name.trim(),
      'email': email.trim(),
      'password': password,
    });
    return _saveSession(res);
  }

  Future<User> me() async {
    final res = await _api.get(
      '/me',
      query: {'tzOffsetMinutes': DateTime.now().timeZoneOffset.inMinutes},
    );
    return User.fromJson(res['user'] as Map<String, dynamic>);
  }

  Future<User> selectTrack(String trackId) async {
    final res = await _api.patch('/me', {'selectedTrackId': trackId});
    return User.fromJson(res['user'] as Map<String, dynamic>);
  }

  Future<User> setDailyGoal(int dailyGoal) async {
    final res = await _api.patch('/me', {'dailyGoal': dailyGoal});
    return User.fromJson(res['user'] as Map<String, dynamic>);
  }

  Future<void> logout() => _storage.clear();

  Future<User> _saveSession(Map<String, dynamic> res) async {
    final token = res['token'];
    if (token is! String || token.isEmpty) {
      throw const FormatException('Campo obrigatório ausente: "token"');
    }
    final user = User.fromJson(res['user'] as Map<String, dynamic>);
    await _storage.write(token);
    return user;
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(
    ref.watch(apiClientProvider),
    ref.watch(tokenStorageProvider),
  ),
);
