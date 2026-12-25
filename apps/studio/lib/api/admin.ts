import "server-only";

import { requireSession } from "@/lib/auth/dal";
import { authHeaders } from "@/lib/auth/flows";

import { ApiError } from "./errors";
import { getApiClient } from "./server";
import type {
  Asset,
  AssetPage,
  AssetQuery,
  AssetUpdate,
  AuditPage,
  AuditQuery,
  Category,
  CategoryInput,
  DashboardSummary,
  DuplicateCheckResult,
  LearningPath,
  LearningPathInput,
  Lesson,
  LessonInput,
  LessonQuery,
  Publication,
  PublishRequest,
  RewardConfiguration,
  Script,
  UploadIntent,
  UploadIntentInput,
  ValidationReport,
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

/** The entity's ETag. A stale revision answers 412 (precondition_failed). */
const ifMatch = (revision: number) => ({ "If-Match": `"${revision}"` });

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

export async function updateWord(id: string, revision: number, input: WordInput): Promise<Word> {
  const { client, headers } = await authed();
  return unwrap(
    await client.PATCH("/admin/words/{id}", {
      headers,
      params: { path: { id }, header: ifMatch(revision) },
      body: input,
    }),
  );
}

/** Words that already have this written form (same script, case-insensitive), archived included. */
export async function findWrittenFormDuplicates(
  script: Script,
  value: string,
  excludeId?: string,
): Promise<DuplicateCheckResult["duplicates"]> {
  const { client, headers } = await authed();
  const query = { script, value, ...(excludeId ? { excludeId } : {}) };
  return unwrap(await client.GET("/admin/words/duplicates", { headers, params: { query } }))
    .duplicates;
}

export async function listCategories(): Promise<Category[]> {
  const { client, headers } = await authed();
  return unwrap(await client.GET("/admin/categories", { headers }));
}

export async function createCategory(input: CategoryInput): Promise<Category> {
  const { client, headers } = await authed();
  return unwrap(await client.POST("/admin/categories", { headers, body: input }));
}

export async function getCategory(id: string): Promise<Category> {
  const { client, headers } = await authed();
  return unwrap(await client.GET("/admin/categories/{id}", { headers, params: { path: { id } } }));
}

export async function updateCategory(
  id: string,
  revision: number,
  input: CategoryInput,
): Promise<Category> {
  const { client, headers } = await authed();
  return unwrap(
    await client.PATCH("/admin/categories/{id}", {
      headers,
      params: { path: { id }, header: ifMatch(revision) },
      body: input,
    }),
  );
}

/** Every category id exactly once, in the new order; one transaction. */
export async function reorderCategories(categoryIds: string[]): Promise<Category[]> {
  const { client, headers } = await authed();
  return unwrap(await client.POST("/admin/categories/reorder", { headers, body: { categoryIds } }));
}

export async function listAssets(query: AssetQuery = {}): Promise<AssetPage> {
  const { client, headers } = await authed();
  return unwrap(await client.GET("/admin/assets", { headers, params: { query } }));
}

export async function getAsset(id: string): Promise<Asset> {
  const { client, headers } = await authed();
  return unwrap(await client.GET("/admin/assets/{id}", { headers, params: { path: { id } } }));
}

/** Metadata that does not change the file (alt text). Assets have no revision. */
export async function updateAsset(id: string, input: AssetUpdate): Promise<Asset> {
  const { client, headers } = await authed();
  return unwrap(
    await client.PATCH("/admin/assets/{id}", { headers, params: { path: { id } }, body: input }),
  );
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

export async function listLessons(query: LessonQuery = {}): Promise<Lesson[]> {
  const { client, headers } = await authed();
  return unwrap(await client.GET("/admin/lessons", { headers, params: { query } }));
}

export async function getLesson(id: string): Promise<Lesson> {
  const { client, headers } = await authed();
  return unwrap(await client.GET("/admin/lessons/{id}", { headers, params: { path: { id } } }));
}

export async function createLesson(input: LessonInput): Promise<Lesson> {
  const { client, headers } = await authed();
  return unwrap(await client.POST("/admin/lessons", { headers, body: input }));
}

export async function updateLesson(
  id: string,
  revision: number,
  input: LessonInput,
): Promise<Lesson> {
  const { client, headers } = await authed();
  return unwrap(
    await client.PATCH("/admin/lessons/{id}", {
      headers,
      params: { path: { id }, header: ifMatch(revision) },
      body: input,
    }),
  );
}

export async function listLearningPaths(): Promise<LearningPath[]> {
  const { client, headers } = await authed();
  return unwrap(await client.GET("/admin/learning-paths", { headers }));
}

export async function createLearningPath(input: LearningPathInput): Promise<LearningPath> {
  const { client, headers } = await authed();
  return unwrap(await client.POST("/admin/learning-paths", { headers, body: input }));
}

/** Replaces the path's title, units and lesson order in one transaction. */
export async function replaceLearningPath(
  id: string,
  revision: number,
  input: LearningPathInput,
): Promise<LearningPath> {
  const { client, headers } = await authed();
  return unwrap(
    await client.PUT("/admin/learning-paths/{id}", {
      headers,
      params: { path: { id }, header: ifMatch(revision) },
      body: input,
    }),
  );
}

/**
 * The default reward configuration of the published content. Answers 404 until something is
 * published; the contract has no admin list of configurations.
 */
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
    words.push(...result.items);
    if (!result.nextCursor) break;
    cursor = result.nextCursor;
  }
  return words;
}

/** Checks the whole draft. Changes nothing. */
export async function validateContent(): Promise<ValidationReport> {
  const { client, headers } = await authed();
  return unwrap(await client.POST("/admin/content/validate", { headers }));
}

/** Publishes the draft as a new version, or returns the report that explains why it cannot be. */
export async function publishContent(
  input: PublishRequest,
): Promise<{ publication: Publication } | { report: ValidationReport }> {
  const { client, headers } = await authed();
  const result = await client.POST("/admin/content/publish", { headers, body: input });
  // 422 is a ValidationReport when the draft is invalid, and an Error when the request is.
  if (result.error && "issues" in result.error) return { report: result.error };
  return { publication: unwrap(result) };
}

/** Newest first. */
export async function listPublications(): Promise<Publication[]> {
  const { client, headers } = await authed();
  return unwrap(await client.GET("/admin/content/publications", { headers }));
}

/** Publishes an earlier version again under a new number. The draft does not change. */
export async function rollbackPublication(version: number, notes: string): Promise<Publication> {
  const { client, headers } = await authed();
  return unwrap(
    await client.POST("/admin/content/publications/{version}/rollback", {
      headers,
      params: { path: { version } },
      body: { notes },
    }),
  );
}

export async function listAuditLog(query: AuditQuery = {}): Promise<AuditPage> {
  const { client, headers } = await authed();
  return unwrap(await client.GET("/admin/audit-log", { headers, params: { query } }));
}
