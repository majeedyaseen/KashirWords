import { z } from "zod";

import type {
  Category,
  LearningPath,
  LearningPathInput,
  LearningPathUnit,
  Lesson,
} from "@/lib/api/types";

export const LOCATION_KEY = /^[a-z][A-Za-z0-9]*$/;

/** Blocking rules for one learning path (UX only; the API is final). */
export const learningPathSchema = z.object({
  title: z
    .string()
    .trim()
    .min(1, "Enter a title.")
    .max(120, "Keep the title under 120 characters."),
  units: z.array(
    z.object({
      /** Absent for a new unit: the API assigns the id. */
      id: z.string().min(1).optional(),
      title: z
        .string()
        .trim()
        .min(1, "Enter a unit title.")
        .max(120, "Keep the title under 120 characters."),
      categoryId: z.string().min(1, "Choose a category."),
      locationKey: z
        .string()
        .regex(LOCATION_KEY, "Use a camelCase key such as dalLake.")
        .max(64, "At most 64 characters.")
        .nullable()
        .optional(),
      lessonIds: z.array(z.string()),
    }),
  ),
});

export function sortUnits(paths: LearningPath[]): LearningPath[] {
  return paths.map((path) => ({
    ...path,
    units: [...path.units].sort((a, b) => a.sortOrder - b.sortOrder),
  }));
}

/** Units and paths made in the editor have a local id, never sent to the API. */
const LOCAL = "local:";
export const isLocal = (id: string) => id.startsWith(LOCAL);

export function newPath(): LearningPath {
  return { id: LOCAL + crypto.randomUUID(), title: "", units: [], status: "draft", revision: 0 };
}

export function newUnit(categoryId = ""): LearningPathUnit {
  return {
    id: LOCAL + crypto.randomUUID(),
    title: "",
    categoryId,
    locationKey: null,
    lessonIds: [],
    sortOrder: 0,
  };
}

/** Unit order is the array order. */
export function pathInputFrom(path: LearningPath): LearningPathInput {
  return {
    title: path.title,
    units: path.units.map((unit) => ({
      ...(isLocal(unit.id) ? {} : { id: unit.id }),
      title: unit.title,
      categoryId: unit.categoryId,
      locationKey: unit.locationKey ?? null,
      lessonIds: unit.lessonIds,
    })),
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
