/**
 * MOCK ONLY. Admin content endpoints (dashboard, words, categories) of contracts/openapi.yaml,
 * answered from the in-memory mock store. Mirrors the documented semantics closely enough to
 * exercise the Studio: auth required, If-Match revisions (412), validation (422 with details),
 * duplicate written forms (409), cursor pagination, and a UI-relevant RBAC rule (only
 * Super Admins and Publishers may mark a written form as verified → 403).
 * The real rules live in the backend; this is not a reference implementation.
 */
import { http } from "msw";

import type {
  AdminUser,
  ApiErrorBody,
  Category,
  CategoryInput,
  DashboardSummary,
  ValidationIssue,
  Word,
  WordInput,
  WordPage,
} from "@/lib/api/types";

import { mockStore } from "./mock-content-store";
import { error, userForAccessToken } from "./mock-handlers";

const LANGUAGE_TAG = /^[a-z]{2,3}(-[A-Za-z0-9]{2,8})*$/;
const VERIFIERS = new Set(["superAdmin", "publisher"]);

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

function issue(field: string, message: string, entityType: ValidationIssue["entityType"] = "word") {
  return {
    severity: "error",
    code: "invalid_field",
    message,
    field,
    entityType,
  } satisfies ValidationIssue;
}

function validateWord(input: Partial<WordInput>): ValidationIssue[] {
  const store = mockStore();
  const issues: ValidationIssue[] = [];
  const translations = input.translations ?? [];
  if (translations.length === 0)
    issues.push(issue("translations", "At least one translation is required."));
  translations.forEach((t, i) => {
    if (!LANGUAGE_TAG.test(t.language ?? ""))
      issues.push(issue(`translations[${i}].language`, "Use a BCP 47 language tag such as en."));
    if (!t.value?.trim())
      issues.push(issue(`translations[${i}].value`, "Translation cannot be empty."));
  });
  const scripts = new Set<string>();
  (input.writtenForms ?? []).forEach((f, i) => {
    if (!f.value?.trim())
      issues.push(issue(`writtenForms[${i}].value`, "Written form cannot be empty."));
    if (scripts.has(f.script))
      issues.push(issue(`writtenForms[${i}].script`, "Only one written form per script."));
    scripts.add(f.script);
  });
  (input.categoryIds ?? []).forEach((id, i) => {
    if (!store.categories.has(id)) issues.push(issue(`categoryIds[${i}]`, "Unknown category."));
  });
  const readyAsset = (id: string, kind: "audio" | "image") => {
    const asset = store.assets.get(id);
    return asset?.kind === kind && asset.status === "ready";
  };
  if (input.audioAssetId && !readyAsset(input.audioAssetId, "audio"))
    issues.push(issue("audioAssetId", "Audio must be a ready audio asset."));
  (input.imageAssetIds ?? []).forEach((id, i) => {
    if (!readyAsset(id, "image"))
      issues.push(issue(`imageAssetIds[${i}]`, "Images must be ready image assets."));
  });
  if (input.primaryImageAssetId && !(input.imageAssetIds ?? []).includes(input.primaryImageAssetId))
    issues.push(issue("primaryImageAssetId", "The primary image must be one of the images."));
  return issues;
}

/** Marking a form verified (when it was not verified before) needs a reviewer role. */
function verificationForbidden(user: AdminUser, input: WordInput, previous?: Word): boolean {
  if (user.roles.some((role) => VERIFIERS.has(role))) return false;
  return input.writtenForms.some((form) => {
    if (form.verificationStatus !== "verified") return false;
    const before = previous?.writtenForms.find((f) => f.script === form.script);
    return !(before?.verificationStatus === "verified" && before.value === form.value);
  });
}

function duplicateOf(input: WordInput, excludeId?: string): Word | undefined {
  const values = input.writtenForms.map((f) => `${f.script}:${f.value.trim().toLowerCase()}`);
  for (const word of mockStore().words.values()) {
    if (word.id === excludeId || word.status === "archived") continue;
    if (
      word.writtenForms.some((f) => values.includes(`${f.script}:${f.value.trim().toLowerCase()}`))
    )
      return word;
  }
  return undefined;
}

function matches(word: Word, q: string): boolean {
  const needle = q.trim().toLowerCase();
  return (
    word.translations.some((t) => t.value.toLowerCase().includes(needle)) ||
    word.writtenForms.some((f) => f.value.toLowerCase().includes(needle)) ||
    (word.legacyKey ?? "").toLowerCase().includes(needle)
  );
}

function sortKey(word: Word): string {
  return (
    word.translations.find((t) => t.language === "en")?.value ??
    word.translations[0]?.value ??
    ""
  ).toLowerCase();
}

function toWord(
  input: WordInput,
  base: Pick<Word, "id" | "legacyKey" | "status" | "revision">,
): Word {
  return {
    ...base,
    schemaVersion: 1,
    writtenForms: input.writtenForms.map((f) => ({ ...f, value: f.value.trim() })),
    translations: input.translations.map((t) => ({ language: t.language, value: t.value.trim() })),
    notes: input.notes?.trim() || null,
    categoryIds: input.categoryIds,
    audioAssetId: input.audioAssetId ?? null,
    imageAssetIds: input.imageAssetIds ?? [],
    primaryImageAssetId: input.primaryImageAssetId ?? null,
    visual: input.visual ?? null,
    updatedAt: new Date().toISOString(),
  };
}

function validateCategory(input: Partial<CategoryInput>): ValidationIssue[] {
  const issues: ValidationIssue[] = [];
  if (!input.title?.trim()) issues.push(issue("title", "Title is required.", "category"));
  if (!Number.isInteger(input.sortOrder))
    issues.push(issue("sortOrder", "Sort order must be a whole number.", "category"));
  return issues;
}

export function createMockContentHandlers(baseUrl: string) {
  const url = (path: string) => `${baseUrl}${path}`;
  const unauthorized = () => error(401, "unauthorized", "Not signed in.");

  return [
    http.get(url("/admin/dashboard"), ({ request }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const store = mockStore();
      const words = [...store.words.values()];
      const categories = [...store.categories.values()];
      return Response.json({
        wordCount: words.filter((w) => w.status !== "archived").length,
        categoryCount: categories.filter((c) => c.status !== "archived").length,
        lessonCount: [...store.lessons.values()].filter((l) => l.status !== "archived").length,
        draftChangeCount: store.changed.size,
        activeVersion: null,
        assetsPendingCount: [...store.assets.values()].filter(
          (a) => a.status === "pendingUpload" || a.status === "processing",
        ).length,
        recentPublications: [],
      } satisfies DashboardSummary);
    }),

    http.get(url("/admin/words"), ({ request }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const params = new URL(request.url).searchParams;
      const q = params.get("q");
      const categoryId = params.get("categoryId");
      const status = params.get("status");
      const limit = Math.min(Math.max(Number(params.get("limit") ?? 50) || 50, 1), 200);
      const offset =
        Number(Buffer.from(params.get("cursor") ?? "", "base64url").toString() || 0) || 0;

      const all = [...mockStore().words.values()]
        .filter((w) => (q ? matches(w, q) : true))
        .filter((w) => (categoryId ? w.categoryIds.includes(categoryId) : true))
        .filter((w) => (status ? w.status === status : true))
        .sort((a, b) => sortKey(a).localeCompare(sortKey(b)));
      const items = all.slice(offset, offset + limit);
      const next =
        offset + limit < all.length
          ? Buffer.from(String(offset + limit)).toString("base64url")
          : null;
      return Response.json({ items, nextCursor: next } satisfies WordPage);
    }),

    http.post(url("/admin/words"), async ({ request }) => {
      const user = userForAccessToken(request);
      if (!user) return unauthorized();
      const input = (await request.json()) as WordInput;
      const issues = validateWord(input);
      if (issues.length) return unprocessable(issues);
      if (verificationForbidden(user, input))
        return error(403, "forbidden", "Only reviewers can verify written forms.");
      if (duplicateOf(input))
        return error(409, "duplicate_word", "A word with the same written form already exists.");
      const word = toWord(input, {
        id: crypto.randomUUID(),
        legacyKey: null,
        status: "draft",
        revision: 1,
      });
      mockStore().words.set(word.id, word);
      mockStore().changed.add(word.id);
      return Response.json(word satisfies Word, { status: 201 });
    }),

    http.get(url("/admin/words/:id"), ({ request, params }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const word = mockStore().words.get(String(params.id));
      return word ? Response.json(word satisfies Word) : error(404, "not_found", "Word not found.");
    }),

    http.patch(url("/admin/words/:id"), async ({ request, params }) => {
      const user = userForAccessToken(request);
      if (!user) return unauthorized();
      const existing = mockStore().words.get(String(params.id));
      if (!existing) return error(404, "not_found", "Word not found.");
      if (request.headers.get("if-match") !== String(existing.revision)) {
        return error(412, "revision_mismatch", "The word was changed by someone else.");
      }
      const input = (await request.json()) as WordInput;
      const issues = validateWord(input);
      if (issues.length) return unprocessable(issues);
      if (verificationForbidden(user, input, existing))
        return error(403, "forbidden", "Only reviewers can verify written forms.");
      if (duplicateOf(input, existing.id))
        return error(409, "duplicate_word", "A word with the same written form already exists.");
      const word = toWord(input, { ...existing, revision: existing.revision + 1 });
      mockStore().words.set(word.id, word);
      mockStore().changed.add(word.id);
      return Response.json(word satisfies Word);
    }),

    http.get(url("/admin/categories"), ({ request }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const categories = [...mockStore().categories.values()].sort(
        (a, b) => a.sortOrder - b.sortOrder,
      );
      return Response.json(categories satisfies Category[]);
    }),

    http.post(url("/admin/categories"), async ({ request }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const input = (await request.json()) as CategoryInput;
      const issues = validateCategory(input);
      if (issues.length) return unprocessable(issues);
      const category: Category = {
        id: crypto.randomUUID(),
        legacyKey: null,
        title: input.title.trim(),
        description: input.description?.trim() || null,
        themeKey: input.themeKey?.trim() || null,
        illustrationAssetId: input.illustrationAssetId ?? null,
        sortOrder: input.sortOrder,
        status: input.status ?? "draft",
      };
      mockStore().categories.set(category.id, category);
      mockStore().changed.add(category.id);
      return Response.json(category satisfies Category, { status: 201 });
    }),

    http.patch(url("/admin/categories/:id"), async ({ request, params }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const existing = mockStore().categories.get(String(params.id));
      if (!existing) return error(404, "not_found", "Category not found.");
      const input = (await request.json()) as CategoryInput;
      const issues = validateCategory(input);
      if (issues.length) return unprocessable(issues);
      const category: Category = {
        ...existing,
        title: input.title.trim(),
        description: input.description?.trim() || null,
        themeKey: input.themeKey?.trim() || null,
        illustrationAssetId: input.illustrationAssetId ?? existing.illustrationAssetId ?? null,
        sortOrder: input.sortOrder,
        status: input.status ?? existing.status,
      };
      mockStore().categories.set(category.id, category);
      mockStore().changed.add(category.id);
      return Response.json(category satisfies Category);
    }),
  ];
}
