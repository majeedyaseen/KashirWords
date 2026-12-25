import { ScriptText } from "@/components/ui/script-text";
import type { RewardConfiguration, Word } from "@/lib/api/types";

import { DIFFICULTY_LABELS, EXERCISE_TYPES } from "./exercise-types";
import { choiceCountOf, englishOf, totalQuestions, type LessonFormValues } from "./lesson-schema";

/** The lesson as learners would meet it, from the current (unsaved) values. */
export function LessonPreview({
  values,
  words,
  rewards,
}: {
  values: LessonFormValues;
  words: Map<string, Word>;
  rewards: RewardConfiguration | null;
}) {
  const lessonWords = values.wordIds.map((id) => words.get(id)).filter((w): w is Word => !!w);
  const questions = totalQuestions(values);
  return (
    <section
      aria-labelledby="lesson-preview-title"
      className="rounded-lg border border-ink-200 bg-white p-5"
    >
      <h2
        id="lesson-preview-title"
        className="text-xs font-medium tracking-wide text-ink-600 uppercase"
      >
        Preview
      </h2>
      <p className="mt-3 text-lg font-semibold text-ink-900">
        {values.title.trim() || <span className="text-ink-600">Untitled lesson</span>}
      </p>
      <p className="text-xs text-ink-600">
        {lessonWords.length} word(s) · {values.exerciseSequence.length} exercise(s) · {questions}{" "}
        question(s)
        {values.entitlement === "plus" && " · Plus"}
      </p>

      {lessonWords.length > 0 && (
        <ul className="mt-4 flex flex-wrap gap-2" aria-label="Lesson words">
          {lessonWords.map((word) => {
            const form = word.writtenForms[0];
            return (
              <li key={word.id} className="rounded-md border border-ink-200 px-2 py-1 text-sm">
                {word.visual?.kind !== "color" && word.visual && (
                  <span aria-hidden="true" className="mr-1">
                    {word.visual.value}
                  </span>
                )}
                {englishOf(word)}
                {form && (
                  <span className="ml-1 text-ink-600">
                    · <ScriptText script={form.script}>{form.value}</ScriptText>
                  </span>
                )}
              </li>
            );
          })}
        </ul>
      )}

      {values.exerciseSequence.length > 0 && (
        <ol
          className="mt-4 flex list-decimal flex-col gap-1 pl-5 text-sm text-ink-800"
          aria-label="Exercise flow"
        >
          {values.exerciseSequence.map((step, index) => {
            const meta = EXERCISE_TYPES[step.type as keyof typeof EXERCISE_TYPES];
            return (
              <li key={index}>
                {meta?.label ?? step.type} ·{" "}
                {Number.isFinite(step.questionCount) ? step.questionCount : "?"} q ·{" "}
                {DIFFICULTY_LABELS[step.difficulty]}
                {meta?.usesChoices &&
                  choiceCountOf(step) !== null &&
                  ` · ${choiceCountOf(step)} choices`}
                {step.modes.length > 0 && ` · ${step.modes.join(" + ")}`}
              </li>
            );
          })}
        </ol>
      )}

      {rewards && questions > 0 && (
        <p className="mt-4 text-xs text-ink-600">
          Up to {questions * rewards.xpPerCorrect + rewards.perfectLessonBonus} XP (
          {rewards.xpPerCorrect} per correct answer + {rewards.perfectLessonBonus} for a perfect
          lesson), from the reward configuration.
        </p>
      )}
    </section>
  );
}
