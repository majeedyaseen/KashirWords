import { describe, expect, it } from "vitest";

import { ApiError, userMessageFor } from "@/lib/api/errors";

describe("ApiError", () => {
  it("keeps the contract error body", () => {
    const error = ApiError.from(409, {
      code: "conflict",
      message: "Revision mismatch",
      requestId: "r-1",
    });
    expect(error).toMatchObject({
      status: 409,
      code: "conflict",
      message: "Revision mismatch",
      requestId: "r-1",
    });
  });

  it("falls back to a status-derived code for non-contract bodies", () => {
    expect(ApiError.from(403, "<html>")).toMatchObject({ code: "forbidden" });
    expect(ApiError.from(503, null)).toMatchObject({ code: "server_error" });
  });
});

describe("userMessageFor", () => {
  it.each([
    [401, /sign in again/],
    [403, /permission/],
    [412, /changed this item/],
    [429, /Too many attempts/],
    [500, /had a problem/],
  ])("explains HTTP %i", (status, message) => {
    expect(userMessageFor(ApiError.from(status, null))).toMatch(message);
  });

  it("explains network failures", () => {
    expect(userMessageFor(new TypeError("fetch failed"))).toMatch(/could not be reached/);
  });
});
