import { describe, expect, it } from "vitest";

import {
  learningPathSchema,
  newUnit,
  pathInputFrom,
  pathWarnings,
  sortUnits,
} from "@/features/learning-paths/path-model";
import type { Category, LearningPath, Lesson } from "@/lib/api/types";

const category = (id: string, status: Category["status"] = "published"): Category => ({
  id,
  title: id,
  sortOrder: 0,
  status,
  revision: 1,
});
const lesson = (id: string, categoryId: string, extra: Partial<Lesson> = {}): Lesson => ({
  id,
  title: `Lesson ${id}`,
  categoryId,
  wordIds: ["w"],
  exerciseSequence: [],
  entitlement: "free",
  status: "published",
  revision: 1,
  ...extra,
});
const path = (units: LearningPath["units"]): LearningPath => ({
  id: "p",
  title: "Path",
  units,
  status: "draft",
  revision: 1,
});

describe("path model", () => {
  it("sorts units for display and sends array order without local ids", () => {
    const units = [
      { ...newUnit("b"), id: "u2", sortOrder: 5 },
      { ...newUnit("a"), id: "u1", sortOrder: 1 },
    ];
    const [sorted] = sortUnits([path(units)]);
    expect(sorted!.units.map((u) => u.id)).toEqual(["u1", "u2"]);
    const input = pathInputFrom({ ...sorted!, units: [...sorted!.units, newUnit("c")] });
    expect(input.units.map((u) => u.id)).toEqual(["u1", "u2", undefined]);
    expect(input).not.toHaveProperty("status");
  });

  it("validates titles, categories and camelCase location keys", () => {
    const check = (unit: Partial<LearningPath["units"][number]>) =>
      learningPathSchema.safeParse(pathInputFrom(path([{ ...newUnit("c"), ...unit }])));
    expect(
      check({ title: " ", categoryId: "", locationKey: "Dal Lake" }).error!.issues.map((i) =>
        i.path.join("."),
      ),
    ).toEqual(["units.0.title", "units.0.categoryId", "units.0.locationKey"]);
    expect(check({ title: "Unit", locationKey: "dalLake" }).success).toBe(true);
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
