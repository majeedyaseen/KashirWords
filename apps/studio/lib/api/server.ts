import "server-only";

import { getServerEnv } from "@/lib/env";

import type { ApiClient } from "./client";
import { apiClientForEnv } from "./factory";

let cached: ApiClient | undefined;

/** The API client used by Server Components, Server Actions and Route Handlers. */
export function getApiClient(): ApiClient {
  cached ??= apiClientForEnv(getServerEnv());
  return cached;
}

export function isMockMode(): boolean {
  return getServerEnv().STUDIO_API_MODE === "mock";
}
