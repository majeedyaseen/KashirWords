import type { ServerEnv } from "@/lib/env-schema";
import { createMockFetch } from "@/lib/mocks/mock-fetch";

import { createApiClient, type ApiClient } from "./client";

/**
 * Builds the API client for a server environment. In `mock` mode (opt-in, bannered) requests
 * are answered in-process by `lib/mocks`; otherwise they go to STUDIO_API_BASE_URL.
 */
export function apiClientForEnv(env: ServerEnv): ApiClient {
  return createApiClient({
    baseUrl: env.STUDIO_API_BASE_URL,
    fetch:
      env.STUDIO_API_MODE === "mock"
        ? createMockFetch(env.STUDIO_API_BASE_URL, {
            accessTtlSeconds: env.STUDIO_MOCK_ACCESS_TTL_SECONDS,
          })
        : undefined,
  });
}
