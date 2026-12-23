import { describe, expect, it } from "vitest";

import {
  learningPathsSchema,
  newUnit,
  pathKey,
  pathWarnings,
  sortUnits,
  withSortOrders,
} from "@/features/learning-paths/path-model";
import type { Category, LearningPath, Lesson } from "@/lib/api/types";

const category = (id: string, status: Category["status"] = "published"): Category => ({
  id,
  title: id,
  sortOrder: 0,
  status,
});
const lesson = (id: string, categoryId: string, extra: Partial<Lesson> = {}): Lesson => ({
  id,
  title: `Lesson ${id}`,
  categoryId,
  wordIds: ["w"],
  exerciseSequence: [],
  entitlement: "free",
  status: "published",
  ...extra,
});
const path = (units: LearningPath["units"]): LearningPath => ({ id: "p", title: "Path", units });

describe("path model", () => {
  it("normalises API and zod field paths", () => {
    expect(pathKey("[0].units[1].title")).toBe("0.units.1.title");
    expect(pathKey(".0.units.1.title")).toBe("0.units.1.title");
    expect(pathKey([0, "units", 2, "locationKey"])).toBe("0.units.2.locationKey");
  });

  it("sorts units for display and renumbers them for saving", () => {
    const units = [
      { ...newUnit("b"), id: "u2", sortOrder: 50 },
      { ...newUnit("a"), id: "u1", sortOrder: 5 },
    ];
    expect(sortUnits([path(units)])[0]!.units.map((u) => u.id)).toEqual(["u1", "u2"]);
    expect(withSortOrders([path(units)])[0]!.units.map((u) => u.sortOrder)).toEqual([10, 20]);
  });

  it("validates titles, categories and camelCase location keys", () => {
    const issues = learningPathsSchema
      .safeParse([path([{ ...newUnit(""), title: " ", locationKey: "Dal Lake" }])])
      .error!.issues.map((i) => pathKey(i.path));
    expect(issues).toEqual(["0.units.0.title", "0.units.0.categoryId", "0.units.0.locationKey"]);
    expect(
      learningPathsSchema.safeParse([
        path([{ ...newUnit("c"), title: "Unit", locationKey: "dalLake" }]),
      ]).success,
    ).toBe(true);
  });

  it("warns about unplaced lessons, empty units, mismatched categories and missing map keys", () => {
    const lessons = new Map(
      [
        lesson("l1", "a"),
        lesson("l2", "b"),
        lesson("l3", "a"),
        lesson("old", "a", { status: "archived" }),
      ].map((l) => [l.id, l]),
    );
    const categories = new Map([category("a"), category("b", "archived")].map((c) => [c.id, c]));
    const warnings = pathWarnings(
      [
        path([
          { ...newUnit("a"), title: "First", locationKey: "lake", lessonIds: ["l1", "l2"] },
          { ...newUnit("b"), title: "", lessonIds: [] },
        ]),
      ],
      lessons,
      categories,
    );
    expect(warnings).toEqual([
      "Not in any unit, so learners never reach them: Lesson l3.",
      "“Lesson l2” belongs to another category than Unit 1 (First).",
      "Unit 2 has no lessons.",
      "Unit 2 has no map location key.",
      "Unit 2 uses an archived category.",
    ]);
  });
});
