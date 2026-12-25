"use server";

import { revalidatePath } from "next/cache";

import {
  failureFrom,
  toFormPath,
  type ActionResult,
  type EntityTarget,
} from "@/features/shared/action-result";
import { createLearningPath, replaceLearningPath } from "@/lib/api/admin";
import type { LearningPath } from "@/lib/api/types";
import { requireSession } from "@/lib/auth/dal";

import { learningPathSchema } from "./path-model";

export async function saveLearningPathAction(
  target: EntityTarget | null,
  input: unknown,
): Promise<ActionResult<LearningPath>> {
  await requireSession();
  const parsed = learningPathSchema.safeParse(input);
  if (!parsed.success) {
    const fieldErrors: Record<string, string> = {};
    for (const issue of parsed.error.issues)
      fieldErrors[toFormPath(issue.path.join("."))] ??= issue.message;
    return { ok: false, kind: "validation", message: "Some fields need attention.", fieldErrors };
  }
  try {
    const saved = target
      ? await replaceLearningPath(target.id, target.revision, parsed.data)
      : await createLearningPath(parsed.data);
    revalidatePath("/learning-paths");
    return { ok: true, data: saved };
  } catch (error) {
    return failureFrom(error);
  }
}
