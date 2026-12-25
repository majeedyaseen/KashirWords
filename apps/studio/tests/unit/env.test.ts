import { describe, expect, it } from "vitest";

import { EnvError, parseServerEnv } from "@/lib/env-schema";

const SECRET = "x".repeat(32);
const base = { STUDIO_API_BASE_URL: "http://localhost:8080/v1", STUDIO_SESSION_SECRET: SECRET };

function issuesOf(raw: Record<string, string | undefined>): string[] {
  try {
    parseServerEnv(raw);
    return [];
  } catch (error) {
    return (error as EnvError).issues;
  }
}

describe("parseServerEnv", () => {
  it("accepts the documented defaults, strips trailing slashes and defaults to live mode", () => {
    const env = parseServerEnv({ ...base, STUDIO_API_BASE_URL: "http://localhost:8080/v1/" });
    expect(env.STUDIO_API_BASE_URL).toBe("http://localhost:8080/v1");
    expect(env.STUDIO_API_MODE).toBe("live");
    expect(env.STUDIO_MOCK_ACCESS_TTL_SECONDS).toBe(900);
  });

  it("lists every missing required variable, treating empty strings as unset", () => {
    expect(() => parseServerEnv({})).toThrow(EnvError);
    expect(issuesOf({ STUDIO_SESSION_SECRET: "" })).toEqual([
      "STUDIO_API_BASE_URL is required",
      "STUDIO_SESSION_SECRET is required",
    ]);
  });

  it("rejects non-http URLs, URLs without /v1 and short secrets", () => {
    expect(issuesOf({ ...base, STUDIO_API_BASE_URL: "ftp://example.test/v1" })[0]).toMatch(
      /http\(s\) URL/,
    );
    expect(issuesOf({ ...base, STUDIO_API_BASE_URL: "http://localhost:8080" })[0]).toMatch(
      /end with \/v1/,
    );
    expect(issuesOf({ ...base, STUDIO_SESSION_SECRET: "short" })[0]).toMatch(
      /at least 32 characters/,
    );
  });

  it("accepts mock mode explicitly and rejects unknown modes", () => {
    expect(parseServerEnv({ ...base, STUDIO_API_MODE: "mock" }).STUDIO_API_MODE).toBe("mock");
    expect(issuesOf({ ...base, STUDIO_API_MODE: "fake" })[0]).toMatch(/'live' or 'mock'/);
  });
});
