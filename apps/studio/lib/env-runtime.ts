import { parseServerEnv, type ServerEnv } from "./env-schema";

let cached: ServerEnv | undefined;

/**
 * Reads the validated server environment. Imported directly only by `proxy.ts` (which is not
 * a React Server environment); everything else uses `lib/env.ts`, guarded by `server-only`.
 */
export function readServerEnv(): ServerEnv {
  cached ??= parseServerEnv({
    STUDIO_API_BASE_URL: process.env.STUDIO_API_BASE_URL,
    STUDIO_SESSION_SECRET: process.env.STUDIO_SESSION_SECRET,
    STUDIO_API_MODE: process.env.STUDIO_API_MODE,
    STUDIO_MOCK_ACCESS_TTL_SECONDS: process.env.STUDIO_MOCK_ACCESS_TTL_SECONDS,
  });
  return cached;
}
