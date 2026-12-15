import "server-only";

import { parseServerEnv, type ServerEnv } from "./env-schema";

let cached: ServerEnv | undefined;

/**
 * Validated server environment. Throws `EnvError` with every problem listed if the
 * configuration is invalid. Never import this from a Client Component.
 */
export function getServerEnv(): ServerEnv {
  cached ??= parseServerEnv({
    STUDIO_API_BASE_URL: process.env.STUDIO_API_BASE_URL,
    STUDIO_SESSION_SECRET: process.env.STUDIO_SESSION_SECRET,
  });
  return cached;
}
