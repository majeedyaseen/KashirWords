"use server";

import { revalidatePath } from "next/cache";

import { failureFrom, toFormPath, type ActionResult } from "@/features/shared/action-result";
import { createWord, getWord, listWords, updateWord } from "@/lib/api/admin";
import type { Word } from "@/lib/api/types";
import { requireSession } from "@/lib/auth/dal";

import { wordFormSchema, wordInputFrom } from "./word-schema";

export async function saveWordAction(
  target: { id: string; revision: number } | null,
  values: unknown,
): Promise<ActionResult<Word>> {
  await requireSession();
  const parsed = wordFormSchema.safeParse(values);
  if (!parsed.success) {
    const fieldErrors: Record<string, string> = {};
    for (const issue of parsed.error.issues)
      fieldErrors[toFormPath(issue.path.join("."))] ??= issue.message;
    return { ok: false, kind: "validation", message: "Some fields need attention.", fieldErrors };
  }
  try {
    const original = target ? await getWord(target.id) : undefined;
    const input = wordInputFrom(parsed.data, original);
    const saved = target
      ? await updateWord(target.id, target.revision, input)
      : await createWord(input);
    revalidatePath("/words");
    return { ok: true, data: saved };
  } catch (error) {
    return failureFrom(error);
  }
}

export interface DuplicateCandidate {
  id: string;
  label: string;
  reason: string;
}

/**
 * Advisory duplicate check while editing: searches existing words for exact (case-insensitive)
 * matches of the written forms and English translation. The API makes the final decision (409).
 */
export async function findDuplicatesAction(probe: {
  excludeId?: string;
  writtenForms: { script: string; value: string }[];
  english?: string;
}): Promise<DuplicateCandidate[]> {
  await requireSession();
  const needles = [
    ...probe.writtenForms
      .filter((f) => f.value.trim())
      .map((f) => ({ kind: "form" as const, script: f.script, value: f.value.trim() })),
    ...(probe.english?.trim()
      ? [{ kind: "en" as const, script: "", value: probe.english.trim() }]
      : []),
  ].slice(0, 4);

  const found = new Map<string, DuplicateCandidate>();
  for (const needle of needles) {
    let page;
    try {
      page = await listWords({ q: needle.value, limit: 20 });
    } catch {
      return [...found.values()]; // Advisory only: never block editing on a failed lookup.
    }
    for (const word of page.items ?? []) {
      if (word.id === probe.excludeId || word.status === "archived" || found.has(word.id)) continue;
      const lower = needle.value.toLowerCase();
      const hit =
        needle.kind === "form"
          ? word.writtenForms.some(
              (f) => f.script === needle.script && f.value.toLowerCase() === lower,
            )
          : word.translations.some((t) => t.language === "en" && t.value.toLowerCase() === lower);
      if (!hit) continue;
      found.set(word.id, {
        id: word.id,
        label:
          word.translations.find((t) => t.language === "en")?.value ??
          word.translations[0]?.value ??
          word.id,
        reason:
          needle.kind === "form"
            ? `same ${needle.script} written form “${needle.value}”`
            : `same English translation “${needle.value}”`,
      });
    }
  }
  return [...found.values()];
}
