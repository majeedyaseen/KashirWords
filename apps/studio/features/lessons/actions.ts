"use server";

import { revalidatePath } from "next/cache";

import {
  failureFrom,
  toFormPath,
  type ActionResult,
  type EntityTarget,
} from "@/features/shared/action-result";
import { createLesson, updateLesson } from "@/lib/api/admin";
import type { Lesson } from "@/lib/api/types";
import { requireSession } from "@/lib/auth/dal";

import { lessonFormSchema, lessonInputFrom } from "./lesson-schema";

export async function saveLessonAction(
  target: EntityTarget | null,
  values: unknown,
): Promise<ActionResult<Lesson>> {
  await requireSession();
  const parsed = lessonFormSchema.safeParse(values);
  if (!parsed.success) {
    const fieldErrors: Record<string, string> = {};
    for (const issue of parsed.error.issues)
      fieldErrors[toFormPath(issue.path.join("."))] ??= issue.message;
    return { ok: false, kind: "validation", message: "Some fields need attention.", fieldErrors };
  }
  try {
    const input = lessonInputFrom(parsed.data);
    const saved = target
      ? await updateLesson(target.id, target.revision, input)
      : await createLesson(input);
    revalidatePath("/lessons");
    return { ok: true, data: saved };
  } catch (error) {
    return failureFrom(error);
  }
}
