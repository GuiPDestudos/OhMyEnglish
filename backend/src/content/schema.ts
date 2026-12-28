import { z } from "zod";

// Formato das trilhas e lições (contrato da API). As regras de consistência
// entre campos (cores, ids únicos, quiz x vocabulário...) ficam em validate.ts.

export const TrackSchema = z.object({
  id: z.string().min(1),
  title: z.string().min(1),
  emoji: z.string(),
  description: z.string().min(1),
  color: z.string(),
  units: z.array(z.object({ title: z.string().min(1) })),
});

export const VocabSchema = z.object({
  id: z.string().min(1),
  term: z.string().min(1),
  meaningPt: z.string().min(1),
  emoji: z.string(),
  imageQuery: z.string().min(1),
  example: z.string().min(1),
});

export const ChoiceSchema = z.object({
  id: z.string().min(1),
  text: z.string().min(1),
  correct: z.boolean(),
  feedbackPt: z.string().min(1),
  next: z.string().min(1), // nodeId | "END"
});

export const DialogueNodeSchema = z.object({
  id: z.string().min(1),
  text: z.string().min(1),
  translationPt: z.string().min(1),
  choices: z.array(ChoiceSchema).min(1),
});

export const DialogueSchema = z.object({
  characterName: z.string().min(1),
  characterEmoji: z.string().min(1),
  settingPt: z.string().min(1),
  startNodeId: z.string().min(1),
  nodes: z.array(DialogueNodeSchema).min(1),
});

export const QuizTypeSchema = z.enum(["image_to_word", "audio_to_image", "fill_blank"]);

export const QuizQuestionSchema = z.object({
  id: z.string().min(1),
  type: QuizTypeSchema,
  vocabId: z.string().min(1),
  prompt: z.string().min(1),
  options: z.array(z.string()),
  answer: z.string().min(1),
});

export const TurnSchema = z.object({
  id: z.string().min(1),
  text: z.string().min(1),
  translationPt: z.string().min(1),
  goalPt: z.string().min(1),
  hint: z.string().min(1),
  answers: z.array(z.string().min(1)),
  feedbackPt: z.string().min(1),
});

export const ConversationSchema = z.object({
  characterName: z.string().min(1),
  characterEmoji: z.string().min(1),
  settingPt: z.string().min(1),
  turns: z.array(TurnSchema),
});

const lessonBase = {
  id: z.string().min(1),
  trackId: z.string().min(1),
  order: z.number().int(),
  title: z.string().min(1),
  level: z.union([z.literal(1), z.literal(2), z.literal(3)]),
  speakingEnabled: z.boolean(),
  vocab: z.array(VocabSchema).min(1),
};

export const StandardLessonSchema = z.object({
  ...lessonBase,
  kind: z.literal("standard"),
  dialogue: DialogueSchema,
  quiz: z.array(QuizQuestionSchema),
});

export const ConversationLessonSchema = z.object({
  ...lessonBase,
  kind: z.literal("conversation"),
  conversation: ConversationSchema,
});

// As aulas da v1 não têm `kind`: valem como "standard".
export const LessonSchema = z.preprocess(
  (raw) => (typeof raw === "object" && raw !== null && !("kind" in raw) ? { ...raw, kind: "standard" } : raw),
  z.discriminatedUnion("kind", [StandardLessonSchema, ConversationLessonSchema]),
);

export const TracksFileSchema = z.array(TrackSchema);

export type Track = z.infer<typeof TrackSchema>;
export type Vocab = z.infer<typeof VocabSchema>;
export type Choice = z.infer<typeof ChoiceSchema>;
export type DialogueNode = z.infer<typeof DialogueNodeSchema>;
export type Dialogue = z.infer<typeof DialogueSchema>;
export type QuizQuestion = z.infer<typeof QuizQuestionSchema>;
export type Turn = z.infer<typeof TurnSchema>;
export type StandardLesson = z.infer<typeof StandardLessonSchema>;
export type ConversationLesson = z.infer<typeof ConversationLessonSchema>;
export type Lesson = StandardLesson | ConversationLesson;
