"use server";

import { revalidatePath } from "next/cache";

import { failureFrom, type ActionResult } from "@/features/shared/action-result";
import { saveLearningPaths } from "@/lib/api/admin";
import type { LearningPath } from "@/lib/api/types";
import { requireSession } from "@/lib/auth/dal";

import { learningPathsSchema, pathKey, withSortOrders } from "./path-model";

export async function saveLearningPathsAction(paths: unknown): Promise<ActionResult> {
  await requireSession();
  const parsed = learningPathsSchema.safeParse(paths);
  if (!parsed.success) {
    const fieldErrors: Record<string, string> = {};
    for (const issue of parsed.error.issues) fieldErrors[pathKey(issue.path)] ??= issue.message;
    return { ok: false, kind: "validation", message: "Some fields need attention.", fieldErrors };
  }
  try {
    await saveLearningPaths(withSortOrders(parsed.data as LearningPath[]));
    revalidatePath("/learning-paths");
    return { ok: true, data: undefined };
  } catch (error) {
    const failure = failureFrom(error);
    if (failure.fieldErrors)
      failure.fieldErrors = Object.fromEntries(
        Object.entries(failure.fieldErrors).map(([key, message]) => [pathKey(key), message]),
      );
    return failure;
  }
}
