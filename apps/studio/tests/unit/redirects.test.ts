import { describe, expect, it } from "vitest";

import { safeNextPath } from "@/lib/auth/redirects";

describe("safeNextPath", () => {
  it("keeps Studio paths with their query", () => {
    expect(safeNextPath("/words?page=2")).toBe("/words?page=2");
  });

  it.each([
    undefined,
    null,
    "",
    "https://evil.test",
    "//evil.test",
    "/\\evil.test",
    "/login",
    "/login?next=/x",
    "/api/auth",
  ])("falls back to the dashboard for %s", (value) => {
    expect(safeNextPath(value)).toBe("/dashboard");
  });
});
