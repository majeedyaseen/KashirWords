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
  // Used from milestone S1 (session cookies). Optional until then.
  STUDIO_SESSION_SECRET: z
    .string()
    .min(32, { error: "STUDIO_SESSION_SECRET must be at least 32 characters" })
    .optional()
    .or(z.literal("").transform(() => undefined)),
});

export type ServerEnv = z.infer<typeof serverEnvSchema>;

export class EnvError extends Error {
  constructor(public readonly issues: string[]) {
    super(`Invalid Studio environment:\n- ${issues.join("\n- ")}`);
    this.name = "EnvError";
  }
}

export function parseServerEnv(raw: Record<string, string | undefined>): ServerEnv {
  const result = serverEnvSchema.safeParse(raw);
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
