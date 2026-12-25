"use server";

import { revalidatePath } from "next/cache";

import {
  failureFrom,
  toFormPath,
  type ActionResult,
  type EntityTarget,
} from "@/features/shared/action-result";
import {
  createWord,
  findWrittenFormDuplicates,
  getWord,
  listWords,
  updateWord,
} from "@/lib/api/admin";
import type { Script, Word } from "@/lib/api/types";
import { requireSession } from "@/lib/auth/dal";

import { wordFormSchema, wordInputFrom } from "./word-schema";

export async function saveWordAction(
  target: EntityTarget | null,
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
 * Advisory duplicate check while editing. Written forms use the API's own duplicate rule (the save
 * is refused with 409); a word with the same English translation is allowed and only pointed out.
 */
export async function findDuplicatesAction(probe: {
  excludeId?: string;
  writtenForms: { script: Script; value: string }[];
  english?: string;
}): Promise<DuplicateCandidate[]> {
  await requireSession();
  const found = new Map<string, DuplicateCandidate>();
  const add = (candidate: DuplicateCandidate) => {
    if (!found.has(candidate.id)) found.set(candidate.id, candidate);
  };
  const english = probe.english?.trim();
  try {
    const [forms, words] = await Promise.all([
      Promise.all(
        probe.writtenForms
          .map((f) => ({ script: f.script, value: f.value.trim() }))
          .filter((f) => f.value && f.value.length <= 200)
          .map((f) => findWrittenFormDuplicates(f.script, f.value, probe.excludeId)),
      ),
      english && english.length <= 200 ? listWords({ q: english, limit: 20 }) : undefined,
    ]);
    for (const match of forms.flat())
      add({
        id: match.wordId,
        label: match.value,
        reason: `same ${match.script} written form${match.status === "archived" ? " (archived word)" : ""}`,
      });
    for (const word of words?.items ?? []) {
      if (word.id === probe.excludeId || word.status === "archived") continue;
      const same = word.translations.find(
        (t) => t.language === "en" && t.value.toLowerCase() === english?.toLowerCase(),
      );
      if (same)
        add({
          id: word.id,
          label: same.value,
          reason: `same English translation “${same.value}”`,
        });
    }
  } catch {
    // Advisory only: never block editing on a failed lookup.
  }
  return [...found.values()];
}
