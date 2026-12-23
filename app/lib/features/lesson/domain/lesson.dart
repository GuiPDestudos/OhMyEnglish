import '../../../../core/network/json_utils.dart';

enum QuizType {
  imageToWord('image_to_word'),
  audioToImage('audio_to_image'),
  fillBlank('fill_blank');

  const QuizType(this.wire);
  final String wire;

  static QuizType parse(String value) => QuizType.values.firstWhere(
        (t) => t.wire == value,
        orElse: () =>
            throw FormatException('Campo "type" com valor desconhecido: $value'),
      );
}

class Vocab {
  const Vocab({
    required this.id,
    required this.term,
    required this.meaningPt,
    required this.emoji,
    required this.imageQuery,
    required this.example,
  });

  final String id;
  final String term;
  final String meaningPt;
  final String emoji;
  final String imageQuery;
  final String example;

  factory Vocab.fromJson(Map<String, dynamic> json) => Vocab(
        id: field<String>(json, 'id'),
        term: field<String>(json, 'term'),
        meaningPt: field<String>(json, 'meaningPt'),
        emoji: field<String>(json, 'emoji'),
        imageQuery: field<String>(json, 'imageQuery'),
        example: field<String>(json, 'example'),
      );
}

class Choice {
  const Choice({
    required this.id,
    required this.text,
    required this.correct,
    required this.feedbackPt,
    required this.next,
  });

  final String id;
  final String text;
  final bool correct;
  final String feedbackPt;

  /// Id do próximo nó ou `"END"`.
  final String next;

  static const end = 'END';

  factory Choice.fromJson(Map<String, dynamic> json) => Choice(
        id: field<String>(json, 'id'),
        text: field<String>(json, 'text'),
        correct: field<bool>(json, 'correct'),
        feedbackPt: field<String>(json, 'feedbackPt'),
        next: field<String>(json, 'next'),
      );
}

class DialogueNode {
  const DialogueNode({
    required this.id,
    required this.text,
    required this.translationPt,
    required this.choices,
  });

  final String id;
  final String text;
  final String translationPt;
  final List<Choice> choices;

  factory DialogueNode.fromJson(Map<String, dynamic> json) => DialogueNode(
        id: field<String>(json, 'id'),
        text: field<String>(json, 'text'),
        translationPt: field<String>(json, 'translationPt'),
        choices: objectList(json, 'choices').map(Choice.fromJson).toList(),
      );
}

class Dialogue {
  const Dialogue({
    required this.characterName,
    required this.characterEmoji,
    required this.settingPt,
    required this.startNodeId,
    required this.nodes,
  });

  final String characterName;
  final String characterEmoji;
  final String settingPt;
  final String startNodeId;
  final List<DialogueNode> nodes;

  DialogueNode node(String id) => nodes.firstWhere(
        (n) => n.id == id,
        orElse: () => throw StateError('Nó de diálogo inexistente: $id'),
      );

  factory Dialogue.fromJson(Map<String, dynamic> json) => Dialogue(
        characterName: field<String>(json, 'characterName'),
        characterEmoji: field<String>(json, 'characterEmoji'),
        settingPt: field<String>(json, 'settingPt'),
        startNodeId: field<String>(json, 'startNodeId'),
        nodes: objectList(json, 'nodes').map(DialogueNode.fromJson).toList(),
      );
}

class QuizQuestion {
  const QuizQuestion({
    required this.id,
    required this.type,
    required this.vocabId,
    required this.prompt,
    required this.options,
    required this.answer,
  });

  final String id;
  final QuizType type;
  final String vocabId;
  final String prompt;
  final List<String> options;
  final String answer;

  factory QuizQuestion.fromJson(Map<String, dynamic> json) => QuizQuestion(
        id: field<String>(json, 'id'),
        type: QuizType.parse(field<String>(json, 'type')),
        vocabId: field<String>(json, 'vocabId'),
        prompt: field<String>(json, 'prompt'),
        options: field<List<dynamic>>(json, 'options').cast<String>().toList(),
        answer: field<String>(json, 'answer'),
      );
}

class Lesson {
  const Lesson({
    required this.id,
    required this.trackId,
    required this.order,
    required this.title,
    required this.level,
    required this.speakingEnabled,
    required this.vocab,
    required this.dialogue,
    required this.quiz,
  });

  final String id;
  final String trackId;
  final int order;
  final String title;
  final int level;
  final bool speakingEnabled;
  final List<Vocab> vocab;
  final Dialogue dialogue;
  final List<QuizQuestion> quiz;

  Vocab vocabById(String id) => vocab.firstWhere(
        (v) => v.id == id,
        orElse: () => throw StateError('Vocabulário inexistente: $id'),
      );

  factory Lesson.fromJson(Map<String, dynamic> json) => Lesson(
        id: field<String>(json, 'id'),
        trackId: field<String>(json, 'trackId'),
        order: field<num>(json, 'order').toInt(),
        title: field<String>(json, 'title'),
        level: field<num>(json, 'level').toInt(),
        speakingEnabled: field<bool>(json, 'speakingEnabled'),
        vocab: objectList(json, 'vocab').map(Vocab.fromJson).toList(),
        dialogue: Dialogue.fromJson(field<Map<String, dynamic>>(json, 'dialogue')),
        quiz: objectList(json, 'quiz').map(QuizQuestion.fromJson).toList(),
      );
}

class LessonResult {
  const LessonResult({
    required this.correct,
    required this.total,
    required this.stars,
    required this.xpEarned,
    required this.totalXp,
    required this.streak,
    required this.unlockedLessonId,
  });

  final int correct;
  final int total;
  final int stars;
  final int xpEarned;
  final int totalXp;
  final int streak;
  final String? unlockedLessonId;

  factory LessonResult.fromJson(Map<String, dynamic> json) => LessonResult(
        correct: field<num>(json, 'correct').toInt(),
        total: field<num>(json, 'total').toInt(),
        stars: field<num>(json, 'stars').toInt(),
        xpEarned: field<num>(json, 'xpEarned').toInt(),
        totalXp: field<num>(json, 'totalXp').toInt(),
        streak: field<num>(json, 'streak').toInt(),
        unlockedLessonId: optionalField<String>(json, 'unlockedLessonId'),
      );
}
