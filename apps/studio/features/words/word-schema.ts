import { z } from "zod";

import type { Word, WordInput } from "@/lib/api/types";

export const SCRIPTS = ["Arab", "Deva", "Latn"] as const;
const LANGUAGE_TAG = /^[a-z]{2,3}(-[A-Za-z0-9]{2,8})*$/;

/** Mirrors WordInput (UX only; the API is final). No value here is ever generated. */
export const wordFormSchema = z
  .object({
    writtenForms: z.array(
      z.object({
        script: z.enum(SCRIPTS),
        value: z.string().trim().min(1, "Enter the written form, or remove this row."),
        verificationStatus: z.enum(["legacy", "unverified", "verified"]),
      }),
    ),
    translations: z
      .array(
        z.object({
          language: z.string().trim().regex(LANGUAGE_TAG, "Use a BCP 47 tag such as en."),
          value: z.string().trim().min(1, "Enter the translation, or remove this row."),
        }),
      )
      .min(1, "Add at least one translation."),
    categoryIds: z.array(z.string()),
    notes: z.string().trim().max(2000, "Keep notes under 2000 characters."),
    audioAssetId: z.string().nullable(),
    imageAssetIds: z.array(z.string()),
    primaryImageAssetId: z.string().nullable(),
  })
  .superRefine((values, ctx) => {
    if (
      values.primaryImageAssetId !== null &&
      !values.imageAssetIds.includes(values.primaryImageAssetId)
    ) {
      ctx.addIssue({
        code: "custom",
        path: ["primaryImageAssetId"],
        message: "The primary image must be one of the word's images.",
      });
    }
    const seen = new Set<string>();
    values.writtenForms.forEach((form, index) => {
      if (seen.has(form.script)) {
        ctx.addIssue({
          code: "custom",
          path: ["writtenForms", index, "script"],
          message: "Only one written form per script.",
        });
      }
      seen.add(form.script);
    });
  });

export type WordFormValues = z.infer<typeof wordFormSchema>;

export function formValuesFrom(word?: Word): WordFormValues {
  return {
    writtenForms: word?.writtenForms.map((form) => ({ ...form })) ?? [],
    translations: word?.translations.map((t) => ({ ...t })) ?? [{ language: "en", value: "" }],
    categoryIds: word?.categoryIds ?? [],
    notes: word?.notes ?? "",
    audioAssetId: word?.audioAssetId ?? null,
    imageAssetIds: word?.imageAssetIds ?? [],
    primaryImageAssetId: word?.primaryImageAssetId ?? null,
  };
}

/** Builds the PATCH/POST body, preserving the field this editor does not manage (visual). */
export function wordInputFrom(values: WordFormValues, original?: Word): WordInput {
  return {
    writtenForms: values.writtenForms,
    translations: values.translations,
    categoryIds: values.categoryIds,
    notes: values.notes || null,
    audioAssetId: values.audioAssetId,
    imageAssetIds: values.imageAssetIds,
    primaryImageAssetId: values.primaryImageAssetId,
    visual: original?.visual ?? null,
  };
}

/**
 * Editing the text of a written form invalidates its review: it becomes `unverified` unless it is
 * back to the originally stored value, in which case the stored status is restored.
 */
export function statusAfterEdit(
  value: string,
  original:
    | {
        value: string;
        verificationStatus: WordFormValues["writtenForms"][number]["verificationStatus"];
      }
    | undefined,
) {
  return original && original.value === value.trim() ? original.verificationStatus : "unverified";
}
