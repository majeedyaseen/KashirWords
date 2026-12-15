import createClient, { type Client } from "openapi-fetch";

import type { paths } from "./schema";

export type ApiClient = Client<paths>;

export interface ApiClientOptions {
  /** API root including `/v1`, e.g. `http://localhost:8080/v1` (from `STUDIO_API_BASE_URL`). */
  baseUrl: string;
  /** Injected for tests and for the BFF layer (S1), which attaches the access token. */
  fetch?: typeof globalThis.fetch;
  headers?: Record<string, string>;
}

/**
 * Typed client for the Kashir Words API, generated from `contracts/openapi.yaml`.
 * Only the Next.js server layer (route handlers / server components) may call the API;
 * browser code goes through the Studio's own `/api` routes (milestone S1).
 */
export function createApiClient({ baseUrl, fetch, headers }: ApiClientOptions): ApiClient {
  return createClient<paths>({ baseUrl, fetch, headers });
}
