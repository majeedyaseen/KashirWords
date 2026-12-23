import { z } from "zod";

import type { Category, LearningPath, LearningPathUnit, Lesson } from "@/lib/api/types";

export const LOCATION_KEY = /^[a-z][A-Za-z0-9]*$/;

/** Blocking rules for PUT /admin/learning-paths (UX only; the API is final). */
export const learningPathsSchema = z.array(
  z.object({
    id: z.string().min(1),
    legacyKey: z.string().nullable().optional(),
    title: z.string().trim().min(1, "Enter a title."),
    units: z.array(
      z.object({
        id: z.string().min(1),
        title: z.string().trim().min(1, "Enter a unit title."),
        categoryId: z.string().min(1, "Choose a category."),
        locationKey: z
          .string()
          .regex(LOCATION_KEY, "Use a camelCase key such as dalLake.")
          .nullable()
          .optional(),
        lessonIds: z.array(z.string()),
        sortOrder: z.number().int(),
      }),
    ),
  }),
);

/** `[0].units[1].title` (API) or ["0","units",1,"title"] (zod) → `0.units.1.title` */
export function pathKey(field: string | (string | number | symbol)[]): string {
  const text = Array.isArray(field) ? field.map(String).join(".") : field;
  return text.replace(/\[(\d+)\]/g, ".$1").replace(/^\./, "");
}

export function sortUnits(paths: LearningPath[]): LearningPath[] {
  return paths.map((path) => ({
    ...path,
    units: [...path.units].sort((a, b) => a.sortOrder - b.sortOrder),
  }));
}

/** Units are saved in display order with sort orders 10, 20, 30… */
export function withSortOrders(paths: LearningPath[]): LearningPath[] {
  return paths.map((path) => ({
    ...path,
    units: path.units.map((unit, index) => ({ ...unit, sortOrder: (index + 1) * 10 })),
  }));
}

export function newUnit(categoryId = ""): LearningPathUnit {
  return {
    id: crypto.randomUUID(),
    title: "",
    categoryId,
    locationKey: null,
    lessonIds: [],
    sortOrder: 0,
  };
}

export function pathWarnings(
  paths: LearningPath[],
  lessons: Map<string, Lesson>,
  categories: Map<string, Category>,
): string[] {
  const warnings: string[] = [];
  const placed = new Set(paths.flatMap((p) => p.units.flatMap((u) => u.lessonIds)));
  const unplaced = [...lessons.values()].filter(
    (l) => !placed.has(l.id) && l.status !== "archived",
  );
  if (unplaced.length)
    warnings.push(
      `Not in any unit, so learners never reach them: ${unplaced.map((l) => l.title).join(", ")}.`,
    );
  for (const path of paths) {
    path.units.forEach((unit, index) => {
      const name = `Unit ${index + 1}${unit.title.trim() ? ` (${unit.title.trim()})` : ""}`;
      if (unit.lessonIds.length === 0) warnings.push(`${name} has no lessons.`);
      if (!unit.locationKey) warnings.push(`${name} has no map location key.`);
      const category = categories.get(unit.categoryId);
      if (category?.status === "archived") warnings.push(`${name} uses an archived category.`);
      for (const id of unit.lessonIds) {
        const lesson = lessons.get(id);
        if (!lesson) warnings.push(`${name} refers to a lesson that no longer exists.`);
        else if (lesson.categoryId && lesson.categoryId !== unit.categoryId)
          warnings.push(`“${lesson.title}” belongs to another category than ${name}.`);
        else if (lesson.status === "archived")
          warnings.push(`“${lesson.title}” in ${name} is archived.`);
      }
    });
  }
  return warnings;
}
