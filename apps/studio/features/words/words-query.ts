import type { ContentStatus, WordQuery } from "@/lib/api/types";

export const PAGE_SIZE = 25;
const STATUSES: readonly ContentStatus[] = ["draft", "published", "archived"];

type Params = Record<string, string | string[] | undefined>;

const first = (value: string | string[] | undefined) =>
  (Array.isArray(value) ? value[0] : value)?.trim() || undefined;

/** URL search params → GET /admin/words query (unknown values are dropped). */
export function wordQueryFrom(params: Params): WordQuery {
  const status = first(params.status);
  return {
    q: first(params.q),
    categoryId: first(params.categoryId),
    status: STATUSES.includes(status as ContentStatus) ? (status as ContentStatus) : undefined,
    cursor: first(params.cursor),
    limit: PAGE_SIZE,
  };
}

/** Builds a /words URL keeping the filters; `cursor: null` returns to the first page. */
export function wordsHref(query: WordQuery, overrides: { cursor?: string | null } = {}): string {
  const params = new URLSearchParams();
  if (query.q) params.set("q", query.q);
  if (query.categoryId) params.set("categoryId", query.categoryId);
  if (query.status) params.set("status", query.status);
  const cursor = overrides.cursor === undefined ? query.cursor : overrides.cursor;
  if (cursor) params.set("cursor", cursor);
  const search = params.toString();
  return search ? `/words?${search}` : "/words";
}
