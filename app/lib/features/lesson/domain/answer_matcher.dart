/// Comparação tolerante para respostas faladas (reconhecimento de voz erra
/// pontuação, caixa e contrações).
abstract final class AnswerMatcher {
  static const _contractions = <String, String>{
    "i'm": 'i am',
    'im': 'i am',
    "you're": 'you are',
    "it's": 'it is',
    "what's": 'what is',
    'whats': 'what is',
    "don't": 'do not',
    'dont': 'do not',
    "can't": 'can not',
    'cant': 'can not',
    "won't": 'will not',
    'wont': 'will not',
    "i'll": 'i will',
    "that's": 'that is',
    'thats': 'that is',
    "let's": 'let us',
  };

  static String normalize(String input) {
    final cleaned = input
        .toLowerCase()
        .replaceAll(RegExp('[\u2018\u2019\u02BC`´]'), "'")
        .replaceAll(RegExp(r"[^a-z0-9' ]"), ' ');
    final words = <String>[];
    for (final raw in cleaned.split(RegExp(r'\s+'))) {
      var w = raw.replaceAll(RegExp(r"^'+|'+$"), '');
      if (w.isEmpty) continue;
      w = _contractions[w] ?? w.replaceAll("'", '');
      words.add(w);
    }
    return words.join(' ');
  }

  /// Similaridade de Levenshtein normalizada (1 = idênticas).
  static double similarity(String a, String b) {
    if (a == b) return 1;
    final maxLen = a.length > b.length ? a.length : b.length;
    if (maxLen == 0) return 1;
    return (maxLen - _distance(a, b)) / maxLen;
  }

  static bool matches(
    String heard,
    String expected, {
    double threshold = 0.8,
  }) {
    final h = normalize(heard);
    final e = normalize(expected);
    if (h.isEmpty || e.isEmpty) return false;
    return similarity(h, e) >= threshold;
  }

  static int _distance(String a, String b) {
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost]
            .reduce((x, y) => x < y ? x : y);
      }
      prev = cur;
    }
    return prev[b.length];
  }
}
