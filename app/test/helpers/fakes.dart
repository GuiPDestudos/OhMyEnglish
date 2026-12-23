import 'package:ohmyenglish/core/storage/token_storage.dart';
import 'package:ohmyenglish/features/auth/data/auth_repository.dart';
import 'package:ohmyenglish/features/auth/domain/user.dart';

class MemoryTokenStorage implements TokenStorage {
  MemoryTokenStorage([this.token]);
  String? token;

  @override
  Future<void> clear() async => token = null;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String value) async => token = value;
}

const testUser = User(
  id: 1,
  name: 'Ana Souza',
  email: 'ana@x.com',
  xp: 120,
  streak: 3,
  selectedTrackId: 'tech',
);

/// Repositório de auth falso. Substitua [onLogin] etc. por cenário.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.hasTokenValue = false, User? user})
      : user = user ?? testUser;

  bool hasTokenValue;
  User user;
  Future<User> Function(String email, String password)? onLogin;
  Future<User> Function()? onMe;
  int loginCalls = 0;
  int logoutCalls = 0;
  String? selectedTrack;

  @override
  Future<bool> hasToken() async => hasTokenValue;

  @override
  Future<User> login(String email, String password) {
    loginCalls++;
    return onLogin != null ? onLogin!(email, password) : Future.value(user);
  }

  @override
  Future<User> register(String name, String email, String password) async =>
      user;

  @override
  Future<User> me() => onMe != null ? onMe!() : Future.value(user);

  @override
  Future<User> selectTrack(String trackId) async {
    selectedTrack = trackId;
    return User(
      id: user.id,
      name: user.name,
      email: user.email,
      xp: user.xp,
      streak: user.streak,
      selectedTrackId: trackId,
    );
  }

  @override
  Future<void> logout() async => logoutCalls++;
}
