/// Leitura estrita de JSON: campo ausente ou com tipo errado lança
/// [FormatException] citando o campo.
T field<T>(Map<String, dynamic> json, String key) {
  final v = json[key];
  if (v is T) return v;
  throw FormatException(
    v == null
        ? 'Campo obrigatório ausente: "$key"'
        : 'Campo "$key" com tipo inválido (esperado $T, veio ${v.runtimeType})',
  );
}

/// Como [field], mas aceita `null`.
T? optionalField<T>(Map<String, dynamic> json, String key) {
  final v = json[key];
  if (v == null) return null;
  if (v is T) return v;
  throw FormatException('Campo "$key" com tipo inválido');
}

List<Map<String, dynamic>> objectList(Map<String, dynamic> json, String key) {
  final list = field<List<dynamic>>(json, key);
  return [
    for (final e in list)
      if (e is Map<String, dynamic>)
        e
      else
        throw FormatException('Item inválido em "$key"'),
  ];
}
