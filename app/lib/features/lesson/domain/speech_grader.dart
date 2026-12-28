/// Correção de uma fala contra várias respostas aceitas. As regras são as
/// mesmas do back end (`backend/src/lessons/speech.ts`) e os dois lados são
/// testados com os mesmos vetores.
library;

import 'dart:math';

/// Palavra exibível da melhor resposta; `ok` se o aluno a disse.
class SpeechWord {
  const SpeechWord(this.text, {required this.ok});
  final String text;
  final bool ok;
}

class SpeechGrade {
  const SpeechGrade({
    required this.exact,
    required this.close,
    required this.score,
    required this.bestAnswer,
    required this.words,
    required this.extras,
  });

  final bool exact;
  final bool close;
  final double score;
  final String bestAnswer;
  final List<SpeechWord> words;

  /// Palavras ditas a mais (que contaram como erro).
  final List<String> extras;
}

/// Curinga das respostas aceitas: consome de 1 a 3 palavras quaisquer.
const _wildcardMark = '{*}';
const _wildcard = '*';

const _noApostrophe = <String, String>{
  'im': 'i am',
  'dont': 'do not',
  'doesnt': 'does not',
  'didnt': 'did not',
  'isnt': 'is not',
  'arent': 'are not',
  'wasnt': 'was not',
  'havent': 'have not',
  'hasnt': 'has not',
  'couldnt': 'could not',
  'wouldnt': 'would not',
  'shouldnt': 'should not',
  'ive': 'i have',
  'youre': 'you are',
  'theyre': 'they are',
  'thats': 'that is',
  'whats': 'what is',
};

const _spoken = <String, String>{
  'gonna': 'going to',
  'wanna': 'want to',
  'gotta': 'got to',
  'kinda': 'kind of',
  'lemme': 'let me',
  'gimme': 'give me',
  'yeah': 'yes',
  'yep': 'yes',
  'yup': 'yes',
  'nope': 'no',
  'nah': 'no',
  'ok': 'okay',
  'cause': 'because',
  'cuz': 'because',
};

const _numbers = <String, String>{
  '0': 'zero', '1': 'one', '2': 'two', '3': 'three', '4': 'four',
  '5': 'five', '6': 'six', '7': 'seven', '8': 'eight', '9': 'nine',
  '10': 'ten', '11': 'eleven', '12': 'twelve', '13': 'thirteen',
  '14': 'fourteen', '15': 'fifteen', '16': 'sixteen', '17': 'seventeen',
  '18': 'eighteen', '19': 'nineteen', '20': 'twenty', '30': 'thirty',
  '40': 'forty', '50': 'fifty', '60': 'sixty', '70': 'seventy',
  '80': 'eighty', '90': 'ninety', //
};

const _fillers = {'um', 'uh', 'uhm', 'er', 'hmm', 'ah', 'oh'};

/// Palavras de cortesia que, ditas a mais, não contam como erro.
const _free = {'please', 'well', 'so', 'okay', 'yes', 'sure', 'just', 'actually'};

/// Trocas sobre a frase inteira, na mesma ordem do back end.
final _rewrites = <(RegExp, String)>[
  (RegExp(r"\b(?:can't|cannot|cant)\b"), 'can not'),
  (RegExp(r"\b(?:won't|wont)\b"), 'will not'),
  (RegExp(r"\b(?:let's|lets)\b"), 'let us'),
  (RegExp(r"n't\b"), ' not'),
  (RegExp(r"'m\b"), ' am'),
  (RegExp(r"'re\b"), ' are'),
  (RegExp(r"'ll\b"), ' will'),
  (RegExp(r"'ve\b"), ' have'),
  (RegExp(r"'d\b"), ' would'),
];

final _isContraction = RegExp(
  r"\b(it|he|she|that|what|where|who|how|there|here|when)'s\b",
);

/// Palavras normalizadas de uma frase (vazio = nada que se possa avaliar).
List<String> speechTokens(String input) {
  var s = input.toLowerCase().replaceAll(RegExp('[\u2018\u2019\u02BC]'), "'");
  for (final (pattern, replacement) in _rewrites) {
    s = s.replaceAll(pattern, replacement);
  }
  s = s
      .replaceAllMapped(_isContraction, (m) => '${m[1]} is')
      .replaceAll("'", '')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ');
  return [
    for (final t in s.split(' '))
      if (t.isNotEmpty)
        for (final part
            in (_noApostrophe[t] ?? _spoken[t] ?? _numbers[t] ?? t).split(' '))
          if (!_fillers.contains(part)) part,
  ];
}

/// Resposta aceita já dividida: palavras exibíveis e a fatia `from..to` de
/// [tokens] de cada uma.
class _Answer {
  _Answer(this.text) {
    for (final word in text.split(RegExp(r'\s+'))) {
      if (word.isEmpty) continue;
      final from = tokens.length;
      final pieces = word.split(_wildcardMark);
      for (var i = 0; i < pieces.length; i++) {
        if (i > 0) tokens.add(_wildcard);
        tokens.addAll(speechTokens(pieces[i]));
      }
      words.add((
        text: word.replaceAll(_wildcardMark, '…'),
        from: from,
        to: tokens.length,
      ));
    }
  }

  final String text;
  final tokens = <String>[];
  final words = <({String text, int from, int to})>[];
}

typedef _Match = ({int distance, List<bool> matched, List<String> extras});

/// Distância de edição por palavras, com curinga e cortesias de graça.
_Match _align(List<String> expected, List<String> heard) {
  final n = expected.length;
  final m = heard.length;
  if (expected.join() == heard.join()) {
    return (distance: 0, matched: List.filled(n, true), extras: const []);
  }
  int extraCost(String t) => _free.contains(t) ? 0 : 1;

  final cost = List.generate(n + 1, (_) => List.filled(m + 1, 0));
  // Último passo de cada célula: (tokens esperados, tokens ouvidos).
  final step = List.generate(n + 1, (_) => List.filled(m + 1, (0, 0)));
  for (var i = 0; i <= n; i++) {
    for (var j = 0; j <= m; j++) {
      var best = i == 0 && j == 0 ? 0 : 1 << 30;
      var from = (0, 0);
      void consider(int di, int dj, int extra) {
        final c = cost[i - di][j - dj] + extra;
        if (c < best) {
          best = c;
          from = (di, dj);
        }
      }

      final want = i > 0 ? expected[i - 1] : null;
      if (i > 0 && j > 0 && want != _wildcard) {
        consider(1, 1, want == heard[j - 1] ? 0 : 1);
      }
      // "backend" e "back end" valem o mesmo.
      if (i > 0 && j > 1 && want == heard[j - 2] + heard[j - 1]) {
        consider(1, 2, 0);
      }
      if (i > 1 && j > 0 && expected[i - 2] + want! == heard[j - 1]) {
        consider(2, 1, 0);
      }
      if (i > 0) consider(1, 0, 1);
      if (j > 0) consider(0, 1, extraCost(heard[j - 1]));
      // Por último: no empate, o curinga é o que falta, não a palavra antes.
      if (want == _wildcard) {
        for (var k = 1; k <= min(3, j); k++) {
          consider(1, k, 0);
        }
      }
      cost[i][j] = best;
      step[i][j] = from;
    }
  }

  final matched = List.filled(n, false);
  final extras = <String>[];
  var i = n;
  var j = m;
  while (i > 0 || j > 0) {
    final (di, dj) = step[i][j];
    if (di == 2) {
      matched[i - 1] = matched[i - 2] = true;
    } else if (di == 1 && dj > 0) {
      matched[i - 1] = dj > 1 ||
          expected[i - 1] == _wildcard ||
          expected[i - 1] == heard[j - 1];
    } else if (di == 0 && extraCost(heard[j - 1]) > 0) {
      extras.add(heard[j - 1]);
    }
    i -= di;
    j -= dj;
  }
  return (distance: cost[n][m], matched: matched, extras: extras.reversed.toList());
}

/// Compara o que foi ouvido (ou digitado) com as respostas aceitas e devolve a
/// mais próxima.
SpeechGrade gradeSpeech(String heard, List<String> answers) {
  final said = speechTokens(heard);
  _Answer? best;
  _Match? match;
  var ratio = double.infinity;
  for (final text in answers) {
    final answer = _Answer(text);
    final alignment = _align(answer.tokens, said);
    final r = answer.tokens.isEmpty
        ? double.infinity
        : alignment.distance / answer.tokens.length;
    // Sem nada ouvido vale a primeira resposta.
    if (best == null || (said.isNotEmpty && r < ratio)) {
      best = answer;
      match = alignment;
      ratio = r;
    }
    if (said.isEmpty || ratio == 0) break;
  }
  final answered = best != null && said.isNotEmpty;
  final exact = answered && ratio == 0;
  final score = answered ? max(0.0, 1 - ratio) : 0.0;
  return SpeechGrade(
    exact: exact,
    close: !exact && score >= 0.6,
    score: score,
    bestAnswer: best?.text ?? '',
    words: [
      for (final w in best?.words ?? const <({String text, int from, int to})>[])
        SpeechWord(
          w.text,
          ok: said.isNotEmpty
              ? match!.matched.sublist(w.from, w.to).every((ok) => ok)
              : w.from == w.to,
        ),
    ],
    extras: answered ? match!.extras : const [],
  );
}
