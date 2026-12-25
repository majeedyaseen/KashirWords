import { describe, expect, it } from "vitest";

import {
  lessonFormSchema,
  lessonFormValuesFrom,
  lessonInputFrom,
  lessonWarnings,
  newExercise,
  totalQuestions,
  type LessonFormValues,
} from "@/features/lessons/lesson-schema";
import type { Lesson, Word } from "@/lib/api/types";

const word = (id: string, english: string, extra: Partial<Word> = {}): Word => ({
  id,
  schemaVersion: 1,
  status: "published",
  writtenForms: [{ script: "Latn", value: `${english}-form`, verificationStatus: "legacy" }],
  translations: [{ language: "en", value: english }],
  categoryIds: [],
  imageAssetIds: [],
  audioAssetId: `audio-${id}`,
  visual: { kind: "emoji", value: "🙂" },
  revision: 1,
  updatedAt: "2026-12-16T00:00:00Z",
  ...extra,
});
const words = new Map(
  [
    word("w1", "One"),
    word("w2", "Two", { audioAssetId: null }),
    word("w3", "Three", { visual: null, writtenForms: [] }),
  ].map((w) => [w.id, w]),
);

const values = (overrides: Partial<LessonFormValues> = {}): LessonFormValues => ({
  ...lessonFormValuesFrom(),
  title: "Lesson",
  wordIds: ["w1", "w2", "w3"],
  exerciseSequence: [{ ...newExercise(), type: "wordRecognition", answerChoiceCount: 3 }],
  ...overrides,
});

describe("lessonFormSchema", () => {
  it("accepts a valid lesson, including unset answer choices (NaN or undefined)", () => {
    expect(lessonFormSchema.safeParse(values()).success).toBe(true);
    expect(lessonFormSchema.safeParse(values({ exerciseSequence: [newExercise()] })).success).toBe(
      true,
    );
    expect(
      lessonFormSchema.safeParse(
        values({ exerciseSequence: [{ ...newExercise(), answerChoiceCount: undefined }] }),
      ).success,
    ).toBe(true);
  });

  it("enforces the contract's limits", () => {
    const issue = (v: LessonFormValues) => lessonFormSchema.safeParse(v).error?.issues[0];
    expect(issue(values({ title: " " }))?.path).toEqual(["title"]);
    expect(issue(values({ wordIds: [] }))?.message).toBe("Add at least one word.");
    expect(
      issue(values({ exerciseSequence: [{ ...newExercise(), questionCount: 21 }] }))?.path,
    ).toEqual(["exerciseSequence", 0, "questionCount"]);
    expect(
      issue(values({ exerciseSequence: [{ ...newExercise(), questionCount: Number.NaN }] }))
        ?.message,
    ).toBe("Enter a question count.");
    expect(
      issue(values({ exerciseSequence: [{ ...newExercise(), answerChoiceCount: 7 }] }))?.message,
    ).toBe("At most 6.");
  });
});

describe("lessonInputFrom", () => {
  it("maps empty selects to null and drops choices the type does not use", () => {
    const input = lessonInputFrom(
      values({
        exerciseSequence: [
          { ...newExercise(), type: "memoryMatching", answerChoiceCount: 4, modes: [] },
          { ...newExercise(), type: "quickChallenge", answerChoiceCount: 4, modes: ["pictures"] },
          { ...newExercise(), type: "quickChallenge", answerChoiceCount: Number.NaN },
        ],
      }),
    );
    expect(input).toMatchObject({
      categoryId: null,
      rewardConfigurationId: null,
      entitlement: "free",
    });
    expect(input.exerciseSequence[0]).toEqual({
      type: "memoryMatching",
      questionCount: 5,
      difficulty: "beginner",
    });
    expect(input.exerciseSequence[1]).toEqual({
      type: "quickChallenge",
      questionCount: 5,
      difficulty: "beginner",
      answerChoiceCount: 4,
      modes: ["pictures"],
    });
    expect(input.exerciseSequence[2]).not.toHaveProperty("answerChoiceCount");
  });

  it("round-trips a stored lesson and keeps type-specific config it cannot edit", () => {
    const lesson: Lesson = {
      id: "l1",
      title: "Stored",
      categoryId: "c1",
      wordIds: ["w1"],
      exerciseSequence: [
        {
          type: "quickChallenge",
          questionCount: 4,
          difficulty: "advanced",
          answerChoiceCount: 3,
          config: { seconds: 12 } as never,
        },
      ],
      rewardConfigurationId: "r1",
      entitlement: "plus",
      status: "draft",
      revision: 1,
    };
    expect(lessonInputFrom(lessonFormValuesFrom(lesson))).toEqual({
      title: "Stored",
      categoryId: "c1",
      wordIds: ["w1"],
      exerciseSequence: lesson.exerciseSequence,
      rewardConfigurationId: "r1",
      entitlement: "plus",
    });
  });
});

describe("lessonWarnings", () => {
  const messages = (v: LessonFormValues) => lessonWarnings(v, words).map((w) => w.message);

  it("flags an empty sequence, missing written forms and missing words", () => {
    const result = messages(values({ wordIds: ["w1", "w3", "gone"], exerciseSequence: [] }));
    expect(result).toContain("1 word(s) in this lesson no longer exist.");
    expect(result).toContain("No exercises yet: learners would have nothing to play.");
    expect(result).toContain("“Three” has no Kashmiri written form.");
  });

  it("flags missing audio and pictures for the exercise types that need them", () => {
    const result = messages(
      values({
        exerciseSequence: [
          { ...newExercise(), type: "listenAndIdentify", answerChoiceCount: 3 },
          { ...newExercise(), type: "pictureRecognition", answerChoiceCount: 3 },
        ],
      }),
    );
    expect(result).toContain("Exercise 1 (Listen and identify) needs audio, missing for: Two.");
    expect(result).toContain(
      "Exercise 2 (Picture recognition) needs a picture or visual, missing for: Three.",
    );
  });

  it("flags answer choices that are unset or exceed the lesson's words", () => {
    const result = messages(
      values({
        exerciseSequence: [
          { ...newExercise(), type: "wordRecognition", answerChoiceCount: 5 },
          { ...newExercise(), type: "wordRecognition" },
        ],
      }),
    );
    expect(
      result.some((m) => m.startsWith("Exercise 1 (Word recognition) asks for 5 answer choices")),
    ).toBe(true);
    expect(result).toContain("Exercise 2 (Word recognition): set how many answer choices to show.");
  });

  it("is quiet for a complete lesson", () => {
    expect(
      messages(
        values({
          wordIds: ["w1"],
          exerciseSequence: [{ ...newExercise(), type: "memoryMatching" }],
        }),
      ),
    ).toEqual([]);
  });
});

it("totals questions across the sequence", () => {
  expect(
    totalQuestions({
      exerciseSequence: [
        { ...newExercise(), questionCount: 4 },
        { ...newExercise(), questionCount: Number.NaN },
        { ...newExercise(), questionCount: 6 },
      ],
    }),
  ).toBe(10);
});
