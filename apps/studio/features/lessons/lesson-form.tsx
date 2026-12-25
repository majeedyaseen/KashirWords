"use client";

import { zodResolver } from "@hookform/resolvers/zod";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { useEffect, useState, useTransition } from "react";
import { useFieldArray, useForm, useWatch, type FieldPath } from "react-hook-form";

import { Alert } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { ConflictDialog } from "@/components/ui/conflict-dialog";
import { FormField } from "@/components/ui/form-field";
import { Input, Select } from "@/components/ui/input";
import { ScriptText } from "@/components/ui/script-text";
import { useToast } from "@/components/ui/toast";
import { VerificationBadge } from "@/components/ui/verification-badge";
import { PublishLink } from "@/features/publishing/publish-link";
import type { Category, Lesson, RewardConfiguration, Word } from "@/lib/api/types";

import { saveLessonAction } from "./actions";
import { DIFFICULTY_LABELS, EXERCISE_TYPES, EXERCISE_TYPE_KEYS } from "./exercise-types";
import {
  englishOf,
  lessonFormSchema,
  lessonFormValuesFrom,
  lessonWarnings,
  newExercise,
  totalQuestions,
  type LessonFormValues,
} from "./lesson-schema";
import { LessonPreview } from "./lesson-preview";
import { WordPicker } from "./word-picker";

function move<T>(items: T[], from: number, to: number): T[] {
  const next = [...items];
  const [item] = next.splice(from, 1);
  next.splice(to, 0, item!);
  return next;
}

export function LessonForm({
  lesson,
  categories,
  words,
  rewards,
  defaultCategoryId,
}: {
  lesson?: Lesson;
  categories: Category[];
  words: Word[];
  rewards: RewardConfiguration | null;
  defaultCategoryId?: string;
}) {
  const router = useRouter();
  const notify = useToast();
  const [pending, startTransition] = useTransition();
  const [serverError, setServerError] = useState<string | null>(null);
  const [conflict, setConflict] = useState(false);
  const wordMap = new Map(words.map((w) => [w.id, w]));

  const form = useForm<LessonFormValues>({
    resolver: zodResolver(lessonFormSchema),
    defaultValues: lessonFormValuesFrom(lesson, { categoryId: defaultCategoryId }),
  });
  const {
    control,
    register,
    handleSubmit,
    setValue,
    setError,
    reset,
    formState: { errors, isDirty },
  } = form;
  const exercises = useFieldArray({ control, name: "exerciseSequence" });
  const values = useWatch({ control }) as LessonFormValues;
  const wordIds = values.wordIds ?? [];

  const revisionKey = lesson ? `${lesson.id}@${lesson.revision}` : "new";
  useEffect(
    () => reset(lessonFormValuesFrom(lesson, { categoryId: defaultCategoryId })),
    // eslint-disable-next-line react-hooks/exhaustive-deps -- revisionKey identifies `lesson`
    [revisionKey, reset],
  );

  const setWords = (ids: string[]) =>
    setValue("wordIds", ids, { shouldDirty: true, shouldValidate: true });
  const warnings = lessonWarnings(
    { ...values, wordIds, exerciseSequence: values.exerciseSequence ?? [] },
    wordMap,
  );

  const onSubmit = handleSubmit((submitted) => {
    setServerError(null);
    startTransition(async () => {
      const result = await saveLessonAction(
        lesson ? { id: lesson.id, revision: lesson.revision } : null,
        submitted,
      );
      if (result.ok) {
        notify({ title: lesson ? "Lesson saved" : "Lesson created as draft", tone: "success" });
        if (lesson) router.refresh();
        else router.push(`/lessons/${result.data.id}`);
        return;
      }
      if (result.kind === "expired") {
        router.push("/login?reason=expired");
        return;
      }
      if (result.kind === "conflict") {
        setConflict(true);
        return;
      }
      setServerError(result.message);
      for (const [field, message] of Object.entries(result.fieldErrors ?? {}))
        setError(field as FieldPath<LessonFormValues>, { message });
    });
  });

  return (
    <form onSubmit={onSubmit} noValidate className="grid gap-8 lg:grid-cols-[minmax(0,1fr)_20rem]">
      <div className="flex flex-col gap-8">
        {serverError && <Alert tone="danger">{serverError}</Alert>}

        <div className="grid gap-4 sm:grid-cols-2">
          <FormField label="Title" error={errors.title?.message} required className="sm:col-span-2">
            <Input {...register("title")} autoComplete="off" />
          </FormField>
          <FormField label="Category" error={errors.categoryId?.message}>
            <Select {...register("categoryId")}>
              <option value="">No category</option>
              {categories.map((category) => (
                <option key={category.id} value={category.id}>
                  {category.title}
                  {category.status === "archived" ? " (archived)" : ""}
                </option>
              ))}
            </Select>
          </FormField>
          <FormField label="Access" hint="Plus stays locked until subscriptions launch.">
            <Select {...register("entitlement")}>
              <option value="free">Free</option>
              <option value="plus">Plus</option>
            </Select>
          </FormField>
        </div>

        <fieldset className="flex flex-col gap-3">
          <legend className="mb-3 text-base font-semibold">Words ({wordIds.length})</legend>
          {errors.wordIds?.message && <Alert tone="danger">{errors.wordIds.message}</Alert>}
          {wordIds.length === 0 ? (
            <p className="text-sm text-ink-600">
              No words yet. Add words below; they are taught in this order.
            </p>
          ) : (
            <ol
              className="flex flex-col divide-y divide-ink-100 rounded-lg border border-ink-200 bg-white"
              aria-label="Lesson words in order"
            >
              {wordIds.map((id, index) => {
                const word = wordMap.get(id);
                const name = word ? englishOf(word) : "Missing word";
                const form = word?.writtenForms[0];
                return (
                  <li key={id} className="flex flex-wrap items-center gap-3 px-4 py-2 text-sm">
                    <span className="w-6 text-right text-ink-600 tabular-nums">{index + 1}.</span>
                    <span className="min-w-28 font-medium text-ink-900">{name}</span>
                    {form ? (
                      <span className="flex items-center gap-2 text-ink-700">
                        <ScriptText script={form.script}>{form.value}</ScriptText>
                        <VerificationBadge status={form.verificationStatus} />
                      </span>
                    ) : (
                      <span className="text-xs text-warning-800">No written form</span>
                    )}
                    {word && !word.audioAssetId && (
                      <span className="text-xs text-warning-800">No audio</span>
                    )}
                    <span className="ml-auto flex items-center gap-1">
                      <Button
                        size="sm"
                        variant="ghost"
                        disabled={index === 0}
                        aria-label={`Move ${name} up`}
                        onClick={() => setWords(move(wordIds, index, index - 1))}
                      >
                        ↑
                      </Button>
                      <Button
                        size="sm"
                        variant="ghost"
                        disabled={index === wordIds.length - 1}
                        aria-label={`Move ${name} down`}
                        onClick={() => setWords(move(wordIds, index, index + 1))}
                      >
                        ↓
                      </Button>
                      <Button
                        size="sm"
                        variant="ghost"
                        aria-label={`Remove ${name}`}
                        onClick={() => setWords(wordIds.filter((existing) => existing !== id))}
                      >
                        Remove
                      </Button>
                    </span>
                  </li>
                );
              })}
            </ol>
          )}
          <WordPicker
            words={words}
            selectedIds={wordIds}
            categoryId={values.categoryId ?? ""}
            onAdd={(id) => setWords([...wordIds, id])}
          />
        </fieldset>

        <fieldset className="flex flex-col gap-3">
          <legend className="mb-3 text-base font-semibold">
            Exercise sequence ({exercises.fields.length} ·{" "}
            {totalQuestions({ exerciseSequence: values.exerciseSequence ?? [] })} questions)
          </legend>
          {exercises.fields.length === 0 && (
            <p className="text-sm text-ink-600">
              No exercises yet. Learners play them in this order.
            </p>
          )}
          {exercises.fields.map((field, index) => {
            const step = values.exerciseSequence?.[index] ?? field;
            const meta = EXERCISE_TYPES[step.type as keyof typeof EXERCISE_TYPES];
            const stepErrors = errors.exerciseSequence?.[index];
            const name = `exercise ${index + 1}`;
            return (
              <div
                key={field.id}
                role="group"
                aria-label={`Exercise ${index + 1}`}
                className="flex flex-col gap-3 rounded-lg border border-ink-200 bg-white p-4"
              >
                <div className="flex items-center gap-2">
                  <h3 className="text-sm font-semibold text-ink-900">Exercise {index + 1}</h3>
                  <span className="text-xs text-ink-600">{meta?.description}</span>
                  <span className="ml-auto flex items-center gap-1">
                    <Button
                      size="sm"
                      variant="ghost"
                      disabled={index === 0}
                      aria-label={`Move ${name} up`}
                      onClick={() => exercises.move(index, index - 1)}
                    >
                      ↑
                    </Button>
                    <Button
                      size="sm"
                      variant="ghost"
                      disabled={index === exercises.fields.length - 1}
                      aria-label={`Move ${name} down`}
                      onClick={() => exercises.move(index, index + 1)}
                    >
                      ↓
                    </Button>
                    <Button
                      size="sm"
                      variant="ghost"
                      aria-label={`Remove ${name}`}
                      onClick={() => exercises.remove(index)}
                    >
                      Remove
                    </Button>
                  </span>
                </div>
                <div className="grid gap-3 sm:grid-cols-[minmax(0,2fr)_minmax(0,1fr)_minmax(0,1.3fr)_minmax(0,1.1fr)]">
                  <FormField label="Type" error={stepErrors?.type?.message}>
                    <Select
                      {...register(`exerciseSequence.${index}.type`, {
                        // Stored config belongs to the previous type.
                        onChange: () => setValue(`exerciseSequence.${index}.config`, undefined),
                      })}
                    >
                      {EXERCISE_TYPE_KEYS.map((type) => (
                        <option key={type} value={type}>
                          {EXERCISE_TYPES[type].label}
                        </option>
                      ))}
                    </Select>
                  </FormField>
                  <FormField
                    label="Questions"
                    hint="1–20"
                    error={stepErrors?.questionCount?.message}
                    required
                  >
                    <Input
                      type="number"
                      min={1}
                      max={20}
                      {...register(`exerciseSequence.${index}.questionCount`, {
                        valueAsNumber: true,
                      })}
                    />
                  </FormField>
                  <FormField label="Difficulty" error={stepErrors?.difficulty?.message}>
                    <Select {...register(`exerciseSequence.${index}.difficulty`)}>
                      {Object.entries(DIFFICULTY_LABELS).map(([value, label]) => (
                        <option key={value} value={value}>
                          {label}
                        </option>
                      ))}
                    </Select>
                  </FormField>
                  <FormField
                    label="Answer choices"
                    hint={meta?.usesChoices ? "2–6" : "Not used by this type"}
                    error={stepErrors?.answerChoiceCount?.message}
                  >
                    <Input
                      type="number"
                      min={2}
                      max={6}
                      disabled={!meta?.usesChoices}
                      {...register(`exerciseSequence.${index}.answerChoiceCount`, {
                        valueAsNumber: true,
                      })}
                    />
                  </FormField>
                </div>
                <div
                  role="group"
                  aria-label={`Modes for exercise ${index + 1}`}
                  className="flex flex-wrap items-center gap-4 text-sm"
                >
                  <span className="text-ink-700">Show as:</span>
                  {(["pictures", "words"] as const).map((mode) => (
                    <label key={mode} className="flex items-center gap-2">
                      <input
                        type="checkbox"
                        value={mode}
                        className="size-4 accent-ink-900"
                        {...register(`exerciseSequence.${index}.modes`)}
                      />
                      {mode === "pictures" ? "Pictures" : "Words"}
                    </label>
                  ))}
                  <span className="text-xs text-ink-600">
                    Leave both empty for the app&apos;s default.
                  </span>
                </div>
              </div>
            );
          })}
          <Button
            variant="secondary"
            className="self-start"
            onClick={() => exercises.append(newExercise())}
          >
            Add exercise
          </Button>
        </fieldset>

        <fieldset className="flex flex-col gap-3">
          <legend className="mb-3 text-base font-semibold">Rewards</legend>
          <FormField
            label="Reward configuration"
            hint={
              rewards
                ? undefined
                : "Reward values are readable only after the first publish. Until then the lesson uses the default configuration."
            }
          >
            <Select {...register("rewardConfigurationId")}>
              <option value="">Use the default configuration</option>
              {rewards && (
                <option value={rewards.id}>
                  Pin to the current configuration ({rewards.id.slice(0, 8)})
                </option>
              )}
            </Select>
          </FormField>
          {rewards && (
            <dl className="grid grid-cols-2 gap-x-6 gap-y-1 rounded-md bg-ink-50 px-4 py-3 text-sm sm:grid-cols-4">
              <div>
                <dt className="text-xs text-ink-600">XP per correct</dt>
                <dd>{rewards.xpPerCorrect}</dd>
              </div>
              <div>
                <dt className="text-xs text-ink-600">Perfect lesson bonus</dt>
                <dd>{rewards.perfectLessonBonus}</dd>
              </div>
              <div>
                <dt className="text-xs text-ink-600">Review bonus</dt>
                <dd>{rewards.reviewBonus}</dd>
              </div>
              <div>
                <dt className="text-xs text-ink-600">Stars at accuracy</dt>
                <dd>
                  {rewards.starThresholds
                    .map((t) => `${t.stars}★ ≥ ${Math.round(t.minimumAccuracy * 100)}%`)
                    .join(", ")}
                </dd>
              </div>
            </dl>
          )}
          <p className="text-xs text-ink-600">
            Only the default configuration is available: the API has no list of configurations yet.
          </p>
        </fieldset>

        {warnings.length > 0 && (
          <Alert tone="warning" title={`Check before publishing (${warnings.length})`}>
            <ul className="list-disc pl-4">
              {warnings.map((warning, index) => (
                <li key={index}>{warning.message}</li>
              ))}
            </ul>
          </Alert>
        )}

        <div className="flex items-center gap-3 border-t border-ink-200 pt-6">
          <Button type="submit" loading={pending} disabled={lesson ? !isDirty : false}>
            {lesson ? "Save draft" : "Create draft"}
          </Button>
          <Link href="/lessons" className="text-sm text-ink-700 underline">
            Back to lessons
          </Link>
          <PublishLink saved={Boolean(lesson) && !isDirty} />
        </div>
      </div>

      <aside className="lg:sticky lg:top-6 lg:self-start">
        <LessonPreview
          values={{
            title: values.title ?? "",
            categoryId: values.categoryId ?? "",
            entitlement: values.entitlement ?? "free",
            wordIds,
            exerciseSequence: values.exerciseSequence ?? [],
            rewardConfigurationId: values.rewardConfigurationId ?? "",
          }}
          words={wordMap}
          rewards={rewards}
        />
      </aside>

      <ConflictDialog
        open={conflict}
        onOpenChange={setConflict}
        item="lesson"
        onLoadLatest={() => router.refresh()}
      />
    </form>
  );
}
