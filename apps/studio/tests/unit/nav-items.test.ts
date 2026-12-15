import { describe, expect, it } from "vitest";

import { NAV_ITEMS, isActive } from "@/features/navigation/nav-items";

describe("NAV_ITEMS", () => {
  it("only marks sections delivered so far as implemented", () => {
    expect(NAV_ITEMS.filter((item) => item.implemented).map((item) => item.href)).toEqual([
      "/dashboard",
    ]);
  });

  it("has unique hrefs", () => {
    const hrefs = NAV_ITEMS.map((item) => item.href);
    expect(new Set(hrefs).size).toBe(hrefs.length);
  });
});

describe("isActive", () => {
  const words = NAV_ITEMS.find((item) => item.href === "/words")!;

  it("matches the section and its sub-routes only", () => {
    expect(isActive(words, "/words")).toBe(true);
    expect(isActive(words, "/words/123")).toBe(true);
    expect(isActive(words, "/wordsmith")).toBe(false);
    expect(isActive(words, "/dashboard")).toBe(false);
  });
});
