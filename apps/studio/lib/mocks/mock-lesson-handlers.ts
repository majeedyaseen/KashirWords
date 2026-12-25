/**
 * MOCK ONLY. Lesson, learning-path and reward-configuration endpoints of contracts/openapi.yaml
 * for STUDIO_API_MODE=mock, answered from the in-memory store. Validation mirrors the contract's
 * schema limits (question counts, answer choices, references) closely enough to exercise the
 * Studio. Not a reference implementation of the backend.
 */
import { http } from "msw";

import type {
  LearningPath,
  LearningPathInput,
  Lesson,
  LessonInput,
  RewardConfiguration,
  ValidationIssue,
} from "@/lib/api/types";

import { recordAudit } from "./mock-audit";
import { mockStore } from "./mock-content-store";
import { userForAccessToken } from "./mock-handlers";
import {
  entity,
  error,
  ifMatchFailure,
  issue,
  resolveStatus,
  unauthorized,
  unprocessable,
} from "./mock-responses";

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
    updatedAt: new Date().toISOString(),
  };
}

export function validateLearningPath(
  input: LearningPathInput,
  current?: LearningPath,
): ValidationIssue[] {
  const store = mockStore();
  const issues: ValidationIssue[] = [];
  const add = (field: string, message: string) =>
    issues.push(issue(field, message, "learningPath"));
  if (!input.title?.trim()) add("title", "Title is required.");
  const ownUnits = new Set(current?.units.map((u) => u.id));
  // A lesson belongs to at most one path and appears in it once.
  const placed = new Set(
    [...store.learningPaths.values()]
      .filter((path) => path.id !== current?.id)
      .flatMap((path) => path.units.flatMap((u) => u.lessonIds)),
  );
  input.units.forEach((unit, u) => {
    const at = `units[${u}]`;
    if (unit.id && !ownUnits.has(unit.id)) add(`${at}.id`, "No such unit in this path.");
    if (!unit.title?.trim()) add(`${at}.title`, "Title is required.");
    if (!store.categories.has(unit.categoryId)) add(`${at}.categoryId`, "Unknown category.");
    if ((unit.locationKey?.length ?? 0) > 64)
      add(`${at}.locationKey`, "Must be at most 64 characters.");
    unit.lessonIds.forEach((id, l) => {
      if (!store.lessons.has(id)) add(`${at}.lessonIds[${l}]`, "Unknown lesson.");
      if (placed.has(id)) add(`${at}.lessonIds[${l}]`, "This lesson is already in a unit.");
      placed.add(id);
    });
  });
  return issues;
}

function toLearningPath(input: LearningPathInput, current?: LearningPath): LearningPath {
  return {
    id: current?.id ?? crypto.randomUUID(),
    legacyKey: current?.legacyKey ?? null,
    title: input.title.trim(),
    units: input.units.map((unit, sortOrder) => ({
      id: unit.id ?? crypto.randomUUID(),
      legacyKey: current?.units.find((u) => u.id === unit.id)?.legacyKey ?? null,
      title: unit.title.trim(),
      categoryId: unit.categoryId,
      locationKey: unit.locationKey || null,
      lessonIds: unit.lessonIds,
      sortOrder,
    })),
    status: resolveStatus(input.status, current?.status),
    revision: (current?.revision ?? 0) + 1,
  };
}

export function createMockLessonHandlers(baseUrl: string) {
  const url = (path: string) => `${baseUrl}${path}`;
  return [
    http.get(url("/admin/lessons"), ({ request }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const params = new URL(request.url).searchParams;
      const categoryId = params.get("categoryId");
      const status = params.get("status");
      const lessons = [...mockStore().lessons.values()]
        .filter((l) => (categoryId ? l.categoryId === categoryId : true))
        .filter((l) => (status ? l.status === status : true));
      return Response.json(lessons satisfies Lesson[]);
    }),

    http.get(url("/admin/lessons/:id"), ({ request, params }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const lesson = mockStore().lessons.get(String(params.id));
      return lesson
        ? entity(lesson satisfies Lesson)
        : error(404, "not_found", "Lesson not found.");
    }),

    http.post(url("/admin/lessons"), async ({ request }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const input = (await request.json()) as LessonInput;
      const issues = validateLesson(input);
      if (issues.length) return unprocessable(issues);
      const lesson = toLesson(input, {
        id: crypto.randomUUID(),
        legacyKey: null,
        status: resolveStatus(input.status),
        revision: 1,
      });
      mockStore().lessons.set(lesson.id, lesson);
      recordAudit(request, "lesson.created", "lesson", lesson.id, null, lesson);
      return entity(lesson satisfies Lesson, 201);
    }),

    http.patch(url("/admin/lessons/:id"), async ({ request, params }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const existing = mockStore().lessons.get(String(params.id));
      if (!existing) return error(404, "not_found", "Lesson not found.");
      const stale = ifMatchFailure(request, existing.revision);
      if (stale) return stale;
      const input = (await request.json()) as LessonInput;
      const issues = validateLesson(input);
      if (issues.length) return unprocessable(issues);
      const lesson = toLesson(input, {
        ...existing,
        status: resolveStatus(input.status, existing.status),
        revision: existing.revision + 1,
      });
      mockStore().lessons.set(lesson.id, lesson);
      recordAudit(request, "lesson.updated", "lesson", lesson.id, existing, lesson);
      return entity(lesson satisfies Lesson);
    }),

    http.get(url("/admin/learning-paths"), ({ request }) => {
      if (!userForAccessToken(request)) return unauthorized();
      return Response.json([...mockStore().learningPaths.values()] satisfies LearningPath[]);
    }),

    http.get(url("/admin/learning-paths/:id"), ({ request, params }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const path = mockStore().learningPaths.get(String(params.id));
      return path
        ? entity(path satisfies LearningPath)
        : error(404, "not_found", "Learning path not found.");
    }),

    http.post(url("/admin/learning-paths"), async ({ request }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const input = (await request.json()) as LearningPathInput;
      const issues = validateLearningPath(input);
      if (issues.length) return unprocessable(issues);
      const path = toLearningPath(input);
      mockStore().learningPaths.set(path.id, path);
      recordAudit(request, "learningPath.created", "learningPath", path.id, null, path);
      return entity(path satisfies LearningPath, 201);
    }),

    http.put(url("/admin/learning-paths/:id"), async ({ request, params }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const existing = mockStore().learningPaths.get(String(params.id));
      if (!existing) return error(404, "not_found", "Learning path not found.");
      const stale = ifMatchFailure(request, existing.revision);
      if (stale) return stale;
      const input = (await request.json()) as LearningPathInput;
      const issues = validateLearningPath(input, existing);
      if (issues.length) return unprocessable(issues);
      const path = toLearningPath(input, existing);
      mockStore().learningPaths.set(path.id, path);
      recordAudit(request, "learningPath.updated", "learningPath", path.id, existing, path);
      return entity(path satisfies LearningPath);
    }),

    http.get(url("/config/rewards"), () =>
      Response.json(mockStore().rewards satisfies RewardConfiguration),
    ),
  ];
}
