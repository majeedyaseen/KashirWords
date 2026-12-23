import "server-only";

import { requireSession } from "@/lib/auth/dal";
import { authHeaders } from "@/lib/auth/flows";

import { ApiError } from "./errors";
import { getApiClient } from "./server";
import type {
  Asset,
  AssetQuery,
  Category,
  CategoryInput,
  DashboardSummary,
  LearningPath,
  Lesson,
  LessonInput,
  RewardConfiguration,
  UploadIntent,
  UploadIntentInput,
  Word,
  WordInput,
  WordPage,
  WordQuery,
} from "./types";

/**
 * Typed wrappers for the Studio's admin endpoints. Every call carries the signed-in editor's
 * access token (never exposed to the browser) and throws ApiError on a non-2xx answer.
 */
async function authed() {
  const session = await requireSession();
  return { client: getApiClient(), headers: authHeaders(session) };
}

function unwrap<T>(result: { data?: T; error?: unknown; response: Response }): T {
  if (result.data === undefined) throw ApiError.from(result.response.status, result.error);
  return result.data;
}

export async function getDashboard(): Promise<DashboardSummary> {
  const { client, headers } = await authed();
  return unwrap(await client.GET("/admin/dashboard", { headers }));
}

export async function listWords(query: WordQuery): Promise<WordPage> {
  const { client, headers } = await authed();
  return unwrap(await client.GET("/admin/words", { headers, params: { query } }));
}

export async function getWord(id: string): Promise<Word> {
  const { client, headers } = await authed();
  return unwrap(await client.GET("/admin/words/{id}", { headers, params: { path: { id } } }));
}

export async function createWord(input: WordInput): Promise<Word> {
  const { client, headers } = await authed();
  return unwrap(await client.POST("/admin/words", { headers, body: input }));
}

/** `revision` is sent as If-Match; a stale revision answers 412. */
export async function updateWord(id: string, revision: number, input: WordInput): Promise<Word> {
  const { client, headers } = await authed();
  return unwrap(
    await client.PATCH("/admin/words/{id}", {
      headers,
      params: { path: { id }, header: { "If-Match": String(revision) } },
      body: input,
    }),
  );
}

export async function listCategories(): Promise<Category[]> {
  const { client, headers } = await authed();
  return unwrap(await client.GET("/admin/categories", { headers }));
}

export async function createCategory(input: CategoryInput): Promise<Category> {
  const { client, headers } = await authed();
  return unwrap(await client.POST("/admin/categories", { headers, body: input }));
}

export async function updateCategory(id: string, input: CategoryInput): Promise<Category> {
  const { client, headers } = await authed();
  return unwrap(
    await client.PATCH("/admin/categories/{id}", {
      headers,
      params: { path: { id } },
      body: input,
    }),
  );
}

export async function listAssets(query: AssetQuery = {}): Promise<Asset[]> {
  const { client, headers } = await authed();
  return unwrap(await client.GET("/admin/assets", { headers, params: { query } }));
}

/** Creates the asset record and a presigned upload URL (the file itself never passes through Studio). */
export async function createUploadIntent(input: UploadIntentInput): Promise<UploadIntent> {
  const { client, headers } = await authed();
  return unwrap(await client.POST("/admin/assets/upload-intents", { headers, body: input }));
}

/** The API verifies existence, size, SHA-256 and magic bytes; answers `ready` or `failed`. */
export async function completeAsset(id: string): Promise<Asset> {
  const { client, headers } = await authed();
  return unwrap(
    await client.POST("/admin/assets/{id}/complete", { headers, params: { path: { id } } }),
  );
}

export async function listLessons(): Promise<Lesson[]> {
  const { client, headers } = await authed();
  return unwrap(await client.GET("/admin/lessons", { headers }));
}

export async function createLesson(input: LessonInput): Promise<Lesson> {
  const { client, headers } = await authed();
  return unwrap(await client.POST("/admin/lessons", { headers, body: input }));
}

/** Contract v0.1 has no If-Match for lessons: last write wins (reported as a contract gap). */
export async function updateLesson(id: string, input: LessonInput): Promise<Lesson> {
  const { client, headers } = await authed();
  return unwrap(
    await client.PATCH("/admin/lessons/{id}", { headers, params: { path: { id } }, body: input }),
  );
}

export async function listLearningPaths(): Promise<LearningPath[]> {
  const { client, headers } = await authed();
  return unwrap(await client.GET("/admin/learning-paths", { headers }));
}

/** Replaces the whole draft structure. The API answers 200 with no body. */
export async function saveLearningPaths(paths: LearningPath[]): Promise<void> {
  const { client, headers } = await authed();
  const result = await client.PUT("/admin/learning-paths", { headers, body: paths });
  if (!result.response.ok) throw ApiError.from(result.response.status, result.error);
}

/** The active reward configuration (the contract has no admin list of configurations yet). */
export async function getActiveRewardConfiguration(): Promise<RewardConfiguration> {
  const { client } = await authed();
  return unwrap(await client.GET("/config/rewards"));
}

/** All words, following cursors (lesson builder word picker). */
export async function listAllWords(): Promise<Word[]> {
  const words: Word[] = [];
  let cursor: string | undefined;
  for (let page = 0; page < 50; page++) {
    const result = await listWords({ limit: 200, ...(cursor ? { cursor } : {}) });
    words.push(...(result.items ?? []));
    if (!result.nextCursor) break;
    cursor = result.nextCursor;
  }
  return words;
}
