import { z } from "zod";

import type { Lesson, LessonInput, Word } from "@/lib/api/types";

import { EXERCISE_TYPES, EXERCISE_TYPE_KEYS } from "./exercise-types";

const wholeNumber = (min: number, max: number, label: string) =>
  z
    .number({ error: `Enter ${label}.` })
    .int(`${label[0]!.toUpperCase()}${label.slice(1)} must be a whole number.`)
    .min(min, `At least ${min}.`)
    .max(max, `At most ${max}.`);

/** Blocking rules: the contract's limits. Softer quality checks are `lessonWarnings`. */
export const lessonFormSchema = z.object({
  title: z
    .string()
    .trim()
    .min(1, "Enter a title.")
    .max(120, "Keep the title under 120 characters."),
  categoryId: z.string(),
  entitlement: z.enum(["free", "plus"]),
  wordIds: z.array(z.string()).min(1, "Add at least one word."),
  exerciseSequence: z.array(
    z.object({
      type: z.enum(EXERCISE_TYPE_KEYS as [string, ...string[]]),
      questionCount: wholeNumber(1, 20, "a question count"),
      difficulty: z.enum(["beginner", "intermediate", "advanced"]),
      /** NaN (empty input) or undefined (disabled input) means "not set". */
      answerChoiceCount: z.union([wholeNumber(2, 6, "the answer choices"), z.nan()]).optional(),
      modes: z.array(z.enum(["pictures", "words"])),
      /** Type-specific; no editor yet. Travels with its exercise so reordering never loses it. */
      config: z.record(z.string(), z.unknown()).optional(),
    }),
  ),
  rewardConfigurationId: z.string(),
});

export type LessonFormValues = z.infer<typeof lessonFormSchema>;
export type ExerciseFormValues = LessonFormValues["exerciseSequence"][number];

export const choiceCountOf = (step: Pick<ExerciseFormValues, "answerChoiceCount">) =>
  typeof step.answerChoiceCount === "number" && !Number.isNaN(step.answerChoiceCount)
    ? step.answerChoiceCount
    : null;

export function newExercise(): ExerciseFormValues {
  return {
    type: "wordDiscovery",
    questionCount: 5,
    difficulty: "beginner",
    answerChoiceCount: Number.NaN,
    modes: [],
  };
}

export function lessonFormValuesFrom(
  lesson?: Lesson,
  defaults?: { categoryId?: string },
): LessonFormValues {
  return {
    title: lesson?.title ?? "",
    categoryId: lesson?.categoryId ?? defaults?.categoryId ?? "",
    entitlement: lesson?.entitlement ?? "free",
    wordIds: lesson?.wordIds ?? [],
    exerciseSequence: (lesson?.exerciseSequence ?? []).map((step) => ({
      type: step.type,
      questionCount: step.questionCount,
      difficulty: step.difficulty,
      answerChoiceCount: step.answerChoiceCount ?? Number.NaN,
      modes: step.modes ?? [],
      ...(step.config ? { config: step.config } : {}),
    })),
    rewardConfigurationId: lesson?.rewardConfigurationId ?? "",
  };
}

export function lessonInputFrom(values: LessonFormValues): LessonInput {
  return {
    title: values.title.trim(),
    categoryId: values.categoryId || null,
    entitlement: values.entitlement,
    wordIds: values.wordIds,
    exerciseSequence: values.exerciseSequence.map((step) => {
      const choices = choiceCountOf(step);
      const usesChoices = EXERCISE_TYPES[step.type as keyof typeof EXERCISE_TYPES]?.usesChoices;
      return {
        type: step.type as LessonInput["exerciseSequence"][number]["type"],
        questionCount: step.questionCount,
        difficulty: step.difficulty,
        ...(usesChoices && choices !== null ? { answerChoiceCount: choices } : {}),
        ...(step.modes.length ? { modes: step.modes } : {}),
        ...(step.config
          ? { config: step.config as LessonInput["exerciseSequence"][number]["config"] }
          : {}),
      };
    }),
    rewardConfigurationId: values.rewardConfigurationId || null,
  };
}

export interface LessonWarning {
  message: string;
  /** react-hook-form path the warning belongs to, if any. */
  field?: string;
}

const hasPicture = (word: Word) => word.primaryImageAssetId != null || word.visual != null;

/**
 * Non-blocking quality checks shown while editing. They never invent content; they point at
 * what is missing so the editor can fix it (or knowingly save a draft).
 */
export function lessonWarnings(
  values: LessonFormValues,
  words: Map<string, Word>,
): LessonWarning[] {
  const warnings: LessonWarning[] = [];
  const lessonWords = values.wordIds.map((id) => words.get(id)).filter((w): w is Word => !!w);
  const missing = values.wordIds.length - lessonWords.length;
  if (missing > 0)
    warnings.push({
      message: `${missing} word(s) in this lesson no longer exist.`,
      field: "wordIds",
    });
  if (values.exerciseSequence.length === 0)
    warnings.push({
      message: "No exercises yet: learners would have nothing to play.",
      field: "exerciseSequence",
    });

  for (const word of lessonWords) {
    if (word.status === "archived")
      warnings.push({ message: `“${englishOf(word)}” is archived.`, field: "wordIds" });
    if (word.writtenForms.length === 0)
      warnings.push({
        message: `“${englishOf(word)}” has no Kashmiri written form.`,
        field: "wordIds",
      });
  }

  values.exerciseSequence.forEach((step, index) => {
    const meta = EXERCISE_TYPES[step.type as keyof typeof EXERCISE_TYPES];
    if (!meta) return;
    const at = `exerciseSequence.${index}`;
    const label = `Exercise ${index + 1} (${meta.label})`;
    if (meta.needsAudio) {
      const silent = lessonWords.filter((w) => !w.audioAssetId);
      if (silent.length)
        warnings.push({
          field: at,
          message: `${label} needs audio, missing for: ${silent.map(englishOf).join(", ")}.`,
        });
    }
    if (meta.needsPicture) {
      const blank = lessonWords.filter((w) => !hasPicture(w));
      if (blank.length)
        warnings.push({
          field: at,
          message: `${label} needs a picture or visual, missing for: ${blank.map(englishOf).join(", ")}.`,
        });
    }
    const choices = choiceCountOf(step);
    if (meta.usesChoices && choices !== null && choices > lessonWords.length)
      warnings.push({
        field: at,
        message: `${label} asks for ${choices} answer choices but the lesson has ${lessonWords.length} word(s); distractors would have to come from other lessons.`,
      });
    if (meta.usesChoices && choices === null)
      warnings.push({ field: at, message: `${label}: set how many answer choices to show.` });
  });
  return warnings;
}

export function englishOf(word: Word): string {
  return (
    word.translations.find((t) => t.language === "en")?.value ??
    word.translations[0]?.value ??
    "(no translation)"
  );
}

export function totalQuestions(values: Pick<LessonFormValues, "exerciseSequence">): number {
  return values.exerciseSequence.reduce(
    (sum, step) => sum + (Number.isFinite(step.questionCount) ? step.questionCount : 0),
    0,
  );
}
