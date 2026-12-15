import { describe, expect, it } from "vitest";

import { EnvError, parseServerEnv } from "@/lib/env-schema";

describe("parseServerEnv", () => {
  it("accepts the documented local default and strips trailing slashes", () => {
    const env = parseServerEnv({ STUDIO_API_BASE_URL: "http://localhost:8080/v1/" });
    expect(env.STUDIO_API_BASE_URL).toBe("http://localhost:8080/v1");
    expect(env.STUDIO_SESSION_SECRET).toBeUndefined();
  });

  it("requires STUDIO_API_BASE_URL", () => {
    expect(() => parseServerEnv({})).toThrow(EnvError);
    try {
      parseServerEnv({});
    } catch (error) {
      expect((error as EnvError).issues).toEqual(["STUDIO_API_BASE_URL is required"]);
    }
  });

  it("rejects non-http URLs and URLs without the /v1 prefix", () => {
    expect(() => parseServerEnv({ STUDIO_API_BASE_URL: "ftp://example.test/v1" })).toThrow(
      /http\(s\) URL/,
    );
    expect(() => parseServerEnv({ STUDIO_API_BASE_URL: "http://localhost:8080" })).toThrow(
      /end with \/v1/,
    );
  });

  it("treats an empty session secret as unset but rejects a short one", () => {
    const base = { STUDIO_API_BASE_URL: "http://localhost:8080/v1" };
    expect(parseServerEnv({ ...base, STUDIO_SESSION_SECRET: "" }).STUDIO_SESSION_SECRET).toBe(
      undefined,
    );
    expect(() => parseServerEnv({ ...base, STUDIO_SESSION_SECRET: "short" })).toThrow(
      /at least 32 characters/,
    );
  });
});
