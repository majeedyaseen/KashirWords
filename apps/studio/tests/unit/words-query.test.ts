import { describe, expect, it } from "vitest";

import { PAGE_SIZE, wordQueryFrom, wordsHref } from "@/features/words/words-query";

describe("wordQueryFrom", () => {
  it("maps known params, trims, and drops unknown statuses", () => {
    expect(
      wordQueryFrom({ q: "  apple ", status: "bogus", categoryId: ["c1", "c2"], cursor: "" }),
    ).toEqual({
      q: "apple",
      categoryId: "c1",
      status: undefined,
      cursor: undefined,
      limit: PAGE_SIZE,
    });
    expect(wordQueryFrom({ status: "draft" }).status).toBe("draft");
  });
});

describe("wordsHref", () => {
  it("keeps filters and replaces or clears the cursor", () => {
    const query = { q: "a b", status: "draft" as const, cursor: "MjU" };
    expect(wordsHref(query, { cursor: "NTA" })).toBe("/words?q=a+b&status=draft&cursor=NTA");
    expect(wordsHref(query, { cursor: null })).toBe("/words?q=a+b&status=draft");
    expect(wordsHref({})).toBe("/words");
  });
});
