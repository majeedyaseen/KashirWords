"use server";

import { revalidatePath } from "next/cache";
import { z } from "zod";

import { failureFrom, type ActionResult } from "@/features/shared/action-result";
import { publishContent, rollbackPublication } from "@/lib/api/admin";
import type { Publication } from "@/lib/api/types";
import { requireSession } from "@/lib/auth/dal";

const notesSchema = z
  .string()
  .trim()
  .min(1, "Say what changed.")
  .max(2000, "At most 2000 characters.");
const revisionSchema = z.number().int().min(0);
const versionSchema = z.number().int().min(1);

const invalidNotes = (error: z.ZodError): Extract<ActionResult, { ok: false }> => ({
  ok: false,
  kind: "validation",
  message: error.issues[0]!.message,
});

/** Every page shows statuses that a publication changes. */
const refreshStudio = () => revalidatePath("/", "layout");

/** `draftRevision` is the one that was checked; if the draft changed since, nothing happens. */
export async function publishAction(
  draftRevision: number,
  notes: string,
): Promise<ActionResult<Publication>> {
  await requireSession();
  const parsed = notesSchema.safeParse(notes);
  if (!parsed.success) return invalidNotes(parsed.error);
  try {
    const result = await publishContent({
      notes: parsed.data,
      expectedDraftRevision: revisionSchema.parse(draftRevision),
    });
    if ("report" in result)
      return {
        ok: false,
        kind: "validation",
        message: "The draft has errors, so nothing was published. Check it again.",
      };
    refreshStudio();
    return { ok: true, data: result.publication };
  } catch (error) {
    return failureFrom(error);
  }
}

export async function rollbackAction(
  version: number,
  notes: string,
): Promise<ActionResult<Publication>> {
  await requireSession();
  const parsed = notesSchema.safeParse(notes);
  if (!parsed.success) return invalidNotes(parsed.error);
  try {
    const publication = await rollbackPublication(versionSchema.parse(version), parsed.data);
    refreshStudio();
    return { ok: true, data: publication };
  } catch (error) {
    return failureFrom(error);
  }
}
