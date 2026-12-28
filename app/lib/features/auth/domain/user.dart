import '../../../core/network/json_utils.dart';

class User {
  const User({
    required this.id,
    required this.name,
    required this.email,
    required this.xp,
    required this.streak,
    required this.selectedTrackId,
    this.dailyGoal = 100,
  });

  final int id;
  final String name;
  final String email;
  final int xp;
  final int streak;
  final String? selectedTrackId;

  /// Meta diária de XP (50, 100 ou 200).
  final int dailyGoal;

  factory User.fromJson(Map<String, dynamic> json) => User(
        id: field<num>(json, 'id').toInt(),
        name: field<String>(json, 'name'),
        email: field<String>(json, 'email'),
        xp: field<num>(json, 'xp').toInt(),
        streak: field<num>(json, 'streak').toInt(),
        selectedTrackId: optionalField<String>(json, 'selectedTrackId'),
        dailyGoal: field<num>(json, 'dailyGoal').toInt(),
      );

  /// Primeiro nome, para saudações.
  String get firstName {
    final parts = name.trim().split(RegExp(r'\s+'));
    return parts.isEmpty || parts.first.isEmpty ? name : parts.first;
  }
}
