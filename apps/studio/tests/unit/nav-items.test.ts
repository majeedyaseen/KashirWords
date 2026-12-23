import { describe, expect, it } from "vitest";

import { NAV_ITEMS, isActive, navItemsFor } from "@/features/navigation/nav-items";

const labels = (items: { label: string }[]) => items.map((item) => item.label);

describe("NAV_ITEMS", () => {
  it("only marks sections delivered so far as implemented", () => {
    expect(NAV_ITEMS.filter((item) => item.implemented).map((item) => item.href)).toEqual([
      "/dashboard",
      "/words",
      "/categories",
      "/assets",
      "/lessons",
      "/learning-paths",
    ]);
  });

  it("has unique hrefs", () => {
    const hrefs = NAV_ITEMS.map((item) => item.href);
    expect(new Set(hrefs).size).toBe(hrefs.length);
  });
});

describe("navItemsFor", () => {
  it("shows everything to a Super Admin", () => {
    expect(navItemsFor(["superAdmin"])).toHaveLength(NAV_ITEMS.length);
  });

  it("hides publishing and the audit log from a Content Editor", () => {
    expect(labels(navItemsFor(["contentEditor"]))).toEqual([
      "Dashboard",
      "Words",
      "Categories",
      "Assets",
      "Lessons",
      "Learning paths",
    ]);
  });

  it("shows publishing but not the audit log to a Publisher", () => {
    const items = labels(navItemsFor(["publisher"]));
    expect(items).toContain("Publishing");
    expect(items).not.toContain("Audit log");
  });

  it("combines multiple roles and shows nothing for no roles", () => {
    expect(labels(navItemsFor(["contentEditor", "publisher"]))).toContain("Publishing");
    expect(navItemsFor([])).toEqual([]);
  });
});

describe("isActive", () => {
  const words = NAV_ITEMS.find((item) => item.href === "/words")!;

  it("matches the section and its sub-routes only", () => {
    expect(isActive(words, "/words")).toBe(true);
    expect(isActive(words, "/words/123")).toBe(true);
    expect(isActive(words, "/wordsmith")).toBe(false);
  });
});
