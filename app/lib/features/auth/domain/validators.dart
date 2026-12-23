final _emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

String? validateEmail(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Informe seu e-mail.';
  if (!_emailRe.hasMatch(v)) return 'Digite um e-mail válido.';
  return null;
}

String? validatePassword(String? value) {
  final v = value ?? '';
  if (v.isEmpty) return 'Informe sua senha.';
  if (v.length < 8) return 'A senha precisa ter pelo menos 8 caracteres.';
  if (v.length > 128) return 'A senha pode ter no máximo 128 caracteres.';
  return null;
}

String? validateName(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Informe seu nome.';
  if (v.length > 60) return 'O nome pode ter no máximo 60 caracteres.';
  return null;
}
