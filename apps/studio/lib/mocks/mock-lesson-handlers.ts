/**
 * MOCK ONLY. Lesson, learning-path and reward-configuration endpoints of contracts/openapi.yaml
 * for STUDIO_API_MODE=mock, answered from the in-memory store. Validation mirrors the contract's
 * schema limits (question counts, answer choices, references) closely enough to exercise the
 * Studio. Not a reference implementation of the backend.
 */
import { http } from "msw";

import type {
  ApiErrorBody,
  LearningPath,
  Lesson,
  LessonInput,
  RewardConfiguration,
  ValidationIssue,
} from "@/lib/api/types";

import { mockStore } from "./mock-content-store";
import { error, userForAccessToken } from "./mock-handlers";

const EXERCISE_TYPES = new Set([
  "pictureRecognition",
  "listenAndIdentify",
  "wordRecognition",
  "audioMatching",
  "memoryMatching",
  "dragDropMatching",
  "wordDiscovery",
  "quickChallenge",
  "reviewChallenge",
]);
const DIFFICULTIES = new Set(["beginner", "intermediate", "advanced"]);
const LOCATION_KEY = /^[a-z][A-Za-z0-9]*$/;

const issue = (
  field: string,
  message: string,
  entityType: ValidationIssue["entityType"],
): ValidationIssue => ({ severity: "error", code: "invalid_field", message, field, entityType });

function unprocessable(details: ValidationIssue[]) {
  return Response.json(
    {
      code: "validation_failed",
      message: "Some fields are not valid.",
      details,
      requestId: "mock",
    } satisfies ApiErrorBody,
    { status: 422 },
  );
}

export function validateLesson(input: Partial<LessonInput>): ValidationIssue[] {
  const store = mockStore();
  const issues: ValidationIssue[] = [];
  const add = (field: string, message: string) => issues.push(issue(field, message, "lesson"));
  if (!input.title?.trim()) add("title", "Title is required.");
  const wordIds = input.wordIds ?? [];
  if (wordIds.length === 0) add("wordIds", "A lesson needs at least one word.");
  const seen = new Set<string>();
  wordIds.forEach((id, i) => {
    if (!store.words.has(id)) add(`wordIds[${i}]`, "Unknown word.");
    if (seen.has(id)) add(`wordIds[${i}]`, "This word is already in the lesson.");
    seen.add(id);
  });
  if (input.categoryId && !store.categories.has(input.categoryId))
    add("categoryId", "Unknown category.");
  if (input.rewardConfigurationId && input.rewardConfigurationId !== store.rewards.id)
    add("rewardConfigurationId", "Unknown reward configuration.");
  (input.exerciseSequence ?? []).forEach((step, i) => {
    const at = `exerciseSequence[${i}]`;
    if (!EXERCISE_TYPES.has(step.type)) add(`${at}.type`, "Unknown exercise type.");
    if (!Number.isInteger(step.questionCount) || step.questionCount < 1 || step.questionCount > 20)
      add(`${at}.questionCount`, "Questions must be between 1 and 20.");
    if (!DIFFICULTIES.has(step.difficulty)) add(`${at}.difficulty`, "Unknown difficulty.");
    if (
      step.answerChoiceCount != null &&
      (!Number.isInteger(step.answerChoiceCount) ||
        step.answerChoiceCount < 2 ||
        step.answerChoiceCount > 6)
    )
      add(`${at}.answerChoiceCount`, "Answer choices must be between 2 and 6.");
    if ((step.modes ?? []).some((mode) => mode !== "pictures" && mode !== "words"))
      add(`${at}.modes`, "Modes are pictures and/or words.");
  });
  return issues;
}

function toLesson(
  input: LessonInput,
  base: Pick<Lesson, "id" | "legacyKey" | "status" | "revision">,
): Lesson {
  return {
    ...base,
    title: input.title.trim(),
    categoryId: input.categoryId ?? null,
    wordIds: input.wordIds,
    exerciseSequence: input.exerciseSequence,
    rewardConfigurationId: input.rewardConfigurationId ?? null,
    entitlement: input.entitlement ?? "free",
  };
}

export function validateLearningPaths(paths: LearningPath[]): ValidationIssue[] {
  const store = mockStore();
  const issues: ValidationIssue[] = [];
  const add = (field: string, message: string) =>
    issues.push(issue(field, message, "learningPath"));
  if (!Array.isArray(paths))
    return [issue("", "Expected an array of learning paths.", "learningPath")];
  const unitIds = new Set<string>();
  paths.forEach((path, p) => {
    if (!path.id) add(`[${p}].id`, "Path id is required.");
    if (!path.title?.trim()) add(`[${p}].title`, "Title is required.");
    const lessonsInPath = new Set<string>();
    (path.units ?? []).forEach((unit, u) => {
      const at = `[${p}].units[${u}]`;
      if (!unit.id || unitIds.has(unit.id)) add(`${at}.id`, "Unit ids must be unique.");
      unitIds.add(unit.id);
      if (!unit.title?.trim()) add(`${at}.title`, "Title is required.");
      if (!store.categories.has(unit.categoryId)) add(`${at}.categoryId`, "Unknown category.");
      if (unit.locationKey != null && !LOCATION_KEY.test(unit.locationKey))
        add(`${at}.locationKey`, "Use a camelCase key such as dalLake.");
      if (!Number.isInteger(unit.sortOrder))
        add(`${at}.sortOrder`, "Sort order must be a whole number.");
      (unit.lessonIds ?? []).forEach((id, l) => {
        if (!store.lessons.has(id)) add(`${at}.lessonIds[${l}]`, "Unknown lesson.");
        if (lessonsInPath.has(id))
          add(`${at}.lessonIds[${l}]`, "A lesson can appear only once per path.");
        lessonsInPath.add(id);
      });
    });
  });
  return issues;
}

export function createMockLessonHandlers(baseUrl: string) {
  const url = (path: string) => `${baseUrl}${path}`;
  const unauthorized = () => error(401, "unauthorized", "Not signed in.");

  return [
    http.get(url("/admin/lessons"), ({ request }) => {
      if (!userForAccessToken(request)) return unauthorized();
      return Response.json([...mockStore().lessons.values()] satisfies Lesson[]);
    }),

    http.post(url("/admin/lessons"), async ({ request }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const input = (await request.json()) as LessonInput;
      const issues = validateLesson(input);
      if (issues.length) return unprocessable(issues);
      const lesson = toLesson(input, {
        id: crypto.randomUUID(),
        legacyKey: null,
        status: "draft",
        revision: 1,
      });
      mockStore().lessons.set(lesson.id, lesson);
      mockStore().changed.add(lesson.id);
      return Response.json(lesson satisfies Lesson, { status: 201 });
    }),

    http.patch(url("/admin/lessons/:id"), async ({ request, params }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const existing = mockStore().lessons.get(String(params.id));
      if (!existing) return error(404, "not_found", "Lesson not found.");
      const input = (await request.json()) as LessonInput;
      const issues = validateLesson(input);
      if (issues.length) return unprocessable(issues);
      const lesson = toLesson(input, { ...existing, revision: (existing.revision ?? 1) + 1 });
      mockStore().lessons.set(lesson.id, lesson);
      mockStore().changed.add(lesson.id);
      return Response.json(lesson satisfies Lesson);
    }),

    http.get(url("/admin/learning-paths"), ({ request }) => {
      if (!userForAccessToken(request)) return unauthorized();
      return Response.json(mockStore().learningPaths satisfies LearningPath[]);
    }),

    http.put(url("/admin/learning-paths"), async ({ request }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const paths = (await request.json()) as LearningPath[];
      const issues = validateLearningPaths(paths);
      if (issues.length) return unprocessable(issues);
      mockStore().learningPaths = structuredClone(paths);
      for (const path of paths) mockStore().changed.add(path.id);
      return new Response(null, { status: 200 });
    }),

    http.get(url("/config/rewards"), () =>
      Response.json(mockStore().rewards satisfies RewardConfiguration),
    ),
  ];
}
