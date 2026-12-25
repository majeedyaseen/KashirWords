/**
 * MOCK ONLY. Admin content endpoints (dashboard, words, categories) of contracts/openapi.yaml,
 * answered from the in-memory mock store. Mirrors the documented semantics closely enough to
 * exercise the Studio: auth required, If-Match revisions (412/428), validation (422 with details),
 * duplicate written forms (409), cursor pagination, and a UI-relevant RBAC rule (only
 * Super Admins and Publishers may mark a written form as verified → 403).
 * The real rules live in the backend; this is not a reference implementation.
 */
import { http } from "msw";

import type {
  AdminUser,
  Category,
  CategoryInput,
  CategoryReorderRequest,
  DashboardSummary,
  DuplicateCheckResult,
  ValidationIssue,
  Word,
  WordInput,
  WordPage,
} from "@/lib/api/types";

import { recordAudit } from "./mock-audit";
import { mockStore } from "./mock-content-store";
import { userForAccessToken } from "./mock-handlers";
import {
  entity,
  error,
  ifMatchFailure,
  issue,
  page,
  resolveStatus,
  unauthorized,
  unprocessable,
} from "./mock-responses";

const LANGUAGE_TAG = /^[a-z]{2,3}(-[A-Za-z0-9]{2,8})*$/;
const VERIFIERS = new Set(["superAdmin", "publisher"]);

function validateWord(input: Partial<WordInput>, previous?: Word): ValidationIssue[] {
  const store = mockStore();
  const issues: ValidationIssue[] = [];
  const translations = input.translations ?? [];
  if (translations.length === 0)
    issues.push(issue("translations", "At least one translation is required.", "word"));
  translations.forEach((t, i) => {
    if (!LANGUAGE_TAG.test(t.language ?? ""))
      issues.push(
        issue(`translations[${i}].language`, "Use a BCP 47 language tag such as en.", "word"),
      );
    if (!t.value?.trim())
      issues.push(issue(`translations[${i}].value`, "Translation cannot be empty.", "word"));
  });
  const scripts = new Set<string>();
  (input.writtenForms ?? []).forEach((f, i) => {
    if (!f.value?.trim())
      issues.push(issue(`writtenForms[${i}].value`, "Written form cannot be empty.", "word"));
    if (scripts.has(f.script))
      issues.push(issue(`writtenForms[${i}].script`, "Only one written form per script.", "word"));
    scripts.add(f.script);
    const unchanged = previous?.writtenForms.some(
      (p) => p.script === f.script && p.value === f.value && p.verificationStatus === "legacy",
    );
    if (f.verificationStatus === "legacy" && !unchanged)
      issues.push(
        issue(
          `writtenForms[${i}].verificationStatus`,
          "legacy is only for spellings imported from the original app.",
          "word",
        ),
      );
  });
  (input.categoryIds ?? []).forEach((id, i) => {
    if (!store.categories.has(id))
      issues.push(issue(`categoryIds[${i}]`, "Unknown category.", "word"));
  });
  const readyAsset = (id: string, kind: "audio" | "image") => {
    const asset = store.assets.get(id);
    return asset?.kind === kind && asset.status === "ready";
  };
  // An asset the word already uses may stay whatever its status.
  if (
    input.audioAssetId &&
    input.audioAssetId !== previous?.audioAssetId &&
    !readyAsset(input.audioAssetId, "audio")
  )
    issues.push(issue("audioAssetId", "Audio must be a ready audio asset.", "word"));
  (input.imageAssetIds ?? []).forEach((id, i) => {
    if (!previous?.imageAssetIds?.includes(id) && !readyAsset(id, "image"))
      issues.push(issue(`imageAssetIds[${i}]`, "Images must be ready image assets.", "word"));
  });
  if (input.primaryImageAssetId && !(input.imageAssetIds ?? []).includes(input.primaryImageAssetId))
    issues.push(
      issue("primaryImageAssetId", "The primary image must be one of the images.", "word"),
    );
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
    if (word.id === excludeId) continue;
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
  return [
    http.get(url("/admin/dashboard"), ({ request }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const store = mockStore();
      const groups = [store.words, store.categories, store.lessons, store.learningPaths];
      const live = (items: Map<string, { status: string }>) =>
        [...items.values()].filter((i) => i.status !== "archived").length;
      return Response.json({
        wordCount: live(store.words),
        categoryCount: live(store.categories),
        lessonCount: live(store.lessons),
        draftChangeCount: groups.reduce(
          (sum, items) => sum + [...items.values()].filter((i) => i.status === "draft").length,
          0,
        ),
        activeVersion: store.publications.find((p) => p.isActive)?.version ?? null,
        assetsPendingCount: [...store.assets.values()].filter(
          (a) => a.status === "pendingUpload" || a.status === "processing",
        ).length,
        recentPublications: store.publications.slice(0, 10),
      } satisfies DashboardSummary);
    }),

    http.get(url("/admin/words"), ({ request }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const params = new URL(request.url).searchParams;
      const q = params.get("q");
      const categoryId = params.get("categoryId");
      const status = params.get("status");
      const all = [...mockStore().words.values()]
        .filter((w) => (q ? matches(w, q) : true))
        .filter((w) => (categoryId ? w.categoryIds.includes(categoryId) : true))
        .filter((w) => (status ? w.status === status : true))
        // Contract order: most recently changed first, then id.
        .sort((a, b) => b.updatedAt.localeCompare(a.updatedAt) || a.id.localeCompare(b.id));
      return Response.json(page(all, params) satisfies WordPage);
    }),

    http.get(url("/admin/words/duplicates"), ({ request }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const params = new URL(request.url).searchParams;
      const script = params.get("script");
      const value = params.get("value")?.trim().toLowerCase();
      if (!script || !value) return error(400, "bad_request", "script and value are required.");
      const duplicates = [...mockStore().words.values()]
        .filter((word) => word.id !== params.get("excludeId"))
        .flatMap((word) =>
          word.writtenForms
            .filter((f) => f.script === script && f.value.toLowerCase() === value)
            .map((f) => ({
              wordId: word.id,
              script: f.script,
              value: f.value,
              status: word.status,
            })),
        );
      return Response.json({ duplicates } satisfies DuplicateCheckResult);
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
        status: resolveStatus(input.status),
        revision: 1,
      });
      mockStore().words.set(word.id, word);
      recordAudit(request, "word.created", "word", word.id, null, word);
      return entity(word satisfies Word, 201);
    }),

    http.get(url("/admin/words/:id"), ({ request, params }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const word = mockStore().words.get(String(params.id));
      return word ? entity(word satisfies Word) : error(404, "not_found", "Word not found.");
    }),

    http.patch(url("/admin/words/:id"), async ({ request, params }) => {
      const user = userForAccessToken(request);
      if (!user) return unauthorized();
      const existing = mockStore().words.get(String(params.id));
      if (!existing) return error(404, "not_found", "Word not found.");
      const stale = ifMatchFailure(request, existing.revision);
      if (stale) return stale;
      const input = (await request.json()) as WordInput;
      const issues = validateWord(input, existing);
      if (issues.length) return unprocessable(issues);
      if (verificationForbidden(user, input, existing))
        return error(403, "forbidden", "Only reviewers can verify written forms.");
      if (duplicateOf(input, existing.id))
        return error(409, "duplicate_word", "A word with the same written form already exists.");
      const word = toWord(input, {
        ...existing,
        status: resolveStatus(input.status, existing.status),
        revision: existing.revision + 1,
      });
      mockStore().words.set(word.id, word);
      recordAudit(request, "word.updated", "word", word.id, existing, word);
      return entity(word satisfies Word);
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
        status: resolveStatus(input.status),
        revision: 1,
      };
      mockStore().categories.set(category.id, category);
      recordAudit(request, "category.created", "category", category.id, null, category);
      return entity(category satisfies Category, 201);
    }),

    http.post(url("/admin/categories/reorder"), async ({ request }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const { categoryIds } = (await request.json()) as CategoryReorderRequest;
      const { categories } = mockStore();
      if (
        categoryIds.length !== categories.size ||
        new Set(categoryIds).size !== categories.size ||
        !categoryIds.every((id) => categories.has(id))
      )
        return error(409, "conflict", "The list of categories has changed. Reload and try again.");
      const ordered = categoryIds.map((id, sortOrder) => {
        const current = categories.get(id)!;
        if (current.sortOrder === sortOrder) return current;
        const moved: Category = {
          ...current,
          sortOrder,
          status: resolveStatus(undefined, current.status),
          revision: current.revision + 1,
        };
        categories.set(id, moved);
        return moved;
      });
      recordAudit(request, "category.reordered", "category", null, null, { categoryIds });
      return Response.json(ordered satisfies Category[]);
    }),

    http.get(url("/admin/categories/:id"), ({ request, params }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const category = mockStore().categories.get(String(params.id));
      return category
        ? entity(category satisfies Category)
        : error(404, "not_found", "Category not found.");
    }),

    http.patch(url("/admin/categories/:id"), async ({ request, params }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const existing = mockStore().categories.get(String(params.id));
      if (!existing) return error(404, "not_found", "Category not found.");
      const stale = ifMatchFailure(request, existing.revision);
      if (stale) return stale;
      const input = (await request.json()) as CategoryInput;
      const issues = validateCategory(input);
      if (issues.length) return unprocessable(issues);
      const category: Category = {
        ...existing,
        title: input.title.trim(),
        description: input.description?.trim() || null,
        themeKey: input.themeKey?.trim() || null,
        illustrationAssetId: input.illustrationAssetId ?? null,
        sortOrder: input.sortOrder,
        status: resolveStatus(input.status, existing.status),
        revision: existing.revision + 1,
      };
      mockStore().categories.set(category.id, category);
      recordAudit(request, "category.updated", "category", category.id, existing, category);
      return entity(category satisfies Category);
    }),
  ];
}
