import { describe, expect, it } from "vitest";

import { failureFrom, toFormPath } from "@/features/shared/action-result";
import { ApiError } from "@/lib/api/errors";

describe("failureFrom", () => {
  it("maps 422 validation details to react-hook-form field paths", () => {
    const error = ApiError.from(422, {
      code: "validation_failed",
      message: "Invalid",
      details: [
        {
          severity: "error",
          code: "invalid_field",
          message: "Translation cannot be empty.",
          field: "translations[0].value",
        },
        {
          severity: "error",
          code: "invalid_field",
          message: "Second message ignored",
          field: "translations[0].value",
        },
      ],
    });
    expect(failureFrom(error)).toEqual({
      ok: false,
      kind: "validation",
      message: "Some fields need attention.",
      fieldErrors: { "translations.0.value": "Translation cannot be empty." },
    });
  });

  it.each([
    [401, "expired"],
    [403, "forbidden"],
    [409, "duplicate"],
    [412, "conflict"],
    [500, "error"],
  ])("maps HTTP %i to %s", (status, kind) => {
    expect(failureFrom(ApiError.from(status, { code: "x", message: "m" })).kind).toBe(kind);
  });

  it("treats network failures as errors", () => {
    expect(failureFrom(new TypeError("fetch failed"))).toMatchObject({
      kind: "error",
      message: expect.stringMatching(/could not be reached/),
    });
  });

  it("converts bracket paths", () => {
    expect(toFormPath("writtenForms[2].script")).toBe("writtenForms.2.script");
  });
});
