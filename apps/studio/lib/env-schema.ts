import { z } from "zod";

/**
 * Server-side environment for the Studio. Parsed lazily (at request time) so that
 * `next build` never needs real values; see `lib/env.ts`.
 */
export const serverEnvSchema = z.object({
  STUDIO_API_BASE_URL: z
    .url({ protocol: /^https?$/, error: "STUDIO_API_BASE_URL must be an http(s) URL" })
    .transform((value) => value.replace(/\/+$/, ""))
    .refine((value) => value.endsWith("/v1"), {
      error: "STUDIO_API_BASE_URL must point at the versioned API root and end with /v1",
    }),
  /** Seals the httpOnly session cookie (iron-session). */
  STUDIO_SESSION_SECRET: z
    .string({ error: "STUDIO_SESSION_SECRET is required" })
    .min(32, { error: "STUDIO_SESSION_SECRET must be at least 32 characters" }),
  /**
   * `live` (default) talks to the real API. `mock` answers API calls in-process from
   * `lib/mocks/` and shows a "MOCK DATA" banner. Never the default.
   */
  STUDIO_API_MODE: z
    .enum(["live", "mock"], { error: "STUDIO_API_MODE must be 'live' or 'mock'" })
    .default("live"),
  /** Mock mode only: lifetime of mock access tokens, to exercise refresh rotation. */
  STUDIO_MOCK_ACCESS_TTL_SECONDS: z.coerce.number().int().min(1).max(86_400).default(900),
});

export type ServerEnv = z.infer<typeof serverEnvSchema>;

export class EnvError extends Error {
  constructor(public readonly issues: string[]) {
    super(`Invalid Studio environment:\n- ${issues.join("\n- ")}`);
    this.name = "EnvError";
  }
}

export function parseServerEnv(raw: Record<string, string | undefined>): ServerEnv {
  // Treat empty strings (e.g. `STUDIO_SESSION_SECRET=` copied from .env.example) as unset.
  const cleaned = Object.fromEntries(
    Object.entries(raw).map(([key, value]) => [key, value === "" ? undefined : value]),
  );
  const result = serverEnvSchema.safeParse(cleaned);
  if (!result.success) {
    throw new EnvError(
      result.error.issues.map((issue) => {
        const key = issue.path.join(".") || "(root)";
        return issue.code === "invalid_type" && issue.input === undefined
          ? `${key} is required`
          : `${key}: ${issue.message}`;
      }),
    );
  }
  return result.data;
}
