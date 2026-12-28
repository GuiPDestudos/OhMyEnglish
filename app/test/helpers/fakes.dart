import 'package:ohmyenglish/core/storage/token_storage.dart';
import 'package:ohmyenglish/features/auth/data/auth_repository.dart';
import 'package:ohmyenglish/features/auth/domain/user.dart';
import 'package:ohmyenglish/features/tracks/data/tracks_repository.dart';
import 'package:ohmyenglish/features/tracks/domain/track.dart';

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
  Future<User> me() {
    meCalls++;
    return onMe != null ? onMe!() : Future.value(user);
  }

  int meCalls = 0;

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
      dailyGoal: user.dailyGoal,
    );
  }

  final dailyGoals = <int>[];
  Object? dailyGoalError;

  @override
  Future<User> setDailyGoal(int dailyGoal) async {
    if (dailyGoalError != null) throw dailyGoalError!;
    dailyGoals.add(dailyGoal);
    return user = User(
      id: user.id,
      name: user.name,
      email: user.email,
      xp: user.xp,
      streak: user.streak,
      selectedTrackId: user.selectedTrackId,
      dailyGoal: dailyGoal,
    );
  }

  @override
  Future<void> logout() async => logoutCalls++;
}

// ---- Trilhas ----------------------------------------------------------

const _trackData = [
  ('basics', 'Básico do dia a dia', '💬', '#5B4BDB'),
  ('tech', 'Engenharia da Computação', '💻', '#0EA5E9'),
  ('work', 'Trabalho', '💼', '#F59E0B'),
  ('study', 'Estudos', '🎓', '#10B981'),
  ('travel', 'Viagens', '✈️', '#FF7A59'),
];

List<TrackSummary> fakeTracks() => [
      for (final t in _trackData)
        TrackSummary.fromJson({
          'id': t.$1,
          'title': t.$2,
          'emoji': t.$3,
          'description': 'desc ${t.$1}',
          'color': t.$4,
          'lessonCount': 2,
        }),
    ];

List<LessonCard> fakeLessons(String trackId, {int firstStars = 0}) => [
      LessonCard(
        id: '$trackId-01',
        title: 'Primeira aula',
        order: 1,
        level: 1,
        locked: false,
        bestStars: firstStars,
      ),
      LessonCard(
        id: '$trackId-02',
        title: 'Segunda aula',
        order: 2,
        level: 2,
        locked: firstStars < 1,
        bestStars: 0,
      ),
    ];

class FakeTracksRepository implements TracksRepository {
  FakeTracksRepository({
    this.firstStars = 0,
    Progress? progress,
    this.units = const [TrackUnit(number: 1, title: 'Começando')],
    this.lessons,
  }) : _progress = progress ??
            const Progress(
              xp: 120,
              streak: 3,
              lessonsCompleted: 1,
              tracks: [
                TrackProgress(trackId: 'basics', completed: 1, total: 2),
              ],
            );

  int firstStars;
  final List<TrackUnit> units;

  /// Substitui as duas lições padrão.
  final List<LessonCard>? lessons;
  final Progress _progress;
  int tracksCalls = 0;
  Object? tracksError;

  @override
  Future<List<TrackSummary>> tracks() async {
    tracksCalls++;
    if (tracksError != null) throw tracksError!;
    return fakeTracks();
  }

  @override
  Future<TrackDetail> track(String id) async => (
        track: fakeTracks().firstWhere((t) => t.id == id),
        units: units,
        lessons: lessons ?? fakeLessons(id, firstStars: firstStars),
      );

  @override
  Future<Progress> progress() async {
    progressCalls++;
    return _progress;
  }

  int progressCalls = 0;
}
