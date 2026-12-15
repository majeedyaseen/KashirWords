import { describe, expect, it } from "vitest";

import {
  formValuesFrom,
  statusAfterEdit,
  wordFormSchema,
  wordInputFrom,
} from "@/features/words/word-schema";
import type { Word } from "@/lib/api/types";

const word: Word = {
  id: "w1",
  legacyKey: "fruits.apple",
  schemaVersion: 1,
  status: "published",
  writtenForms: [{ script: "Latn", value: "Chount", verificationStatus: "legacy" }],
  translations: [{ language: "en", value: "Apple" }],
  notes: null,
  categoryIds: ["c1"],
  audioAssetId: "a1",
  imageAssetIds: ["i1"],
  primaryImageAssetId: "i1",
  visual: { kind: "emoji", value: "🍎" },
  revision: 3,
};

describe("wordFormSchema", () => {
  it("accepts a word with one translation and no written forms", () => {
    expect(wordFormSchema.safeParse(formValuesFrom({ ...word, writtenForms: [] })).success).toBe(
      true,
    );
  });

  it("requires at least one translation, valid language tags and non-empty values", () => {
    const result = wordFormSchema.safeParse({
      writtenForms: [{ script: "Latn", value: " ", verificationStatus: "unverified" }],
      translations: [{ language: "English", value: "" }],
      categoryIds: [],
      notes: "",
    });
    expect(result.success).toBe(false);
    const paths = result.error!.issues.map((issue) => issue.path.join("."));
    expect(paths).toEqual(
      expect.arrayContaining([
        "writtenForms.0.value",
        "translations.0.language",
        "translations.0.value",
      ]),
    );
    expect(
      wordFormSchema.safeParse({ writtenForms: [], translations: [], categoryIds: [], notes: "" })
        .success,
    ).toBe(false);
  });

  it("allows only one written form per script", () => {
    const result = wordFormSchema.safeParse({
      ...formValuesFrom(word),
      writtenForms: [
        { script: "Latn", value: "a", verificationStatus: "unverified" },
        { script: "Latn", value: "b", verificationStatus: "unverified" },
      ],
    });
    expect(result.error?.issues[0]).toMatchObject({
      path: ["writtenForms", 1, "script"],
      message: "Only one written form per script.",
    });
  });
});

describe("wordInputFrom", () => {
  it("preserves assets and the legacy visual this editor does not manage", () => {
    const input = wordInputFrom({ ...formValuesFrom(word), notes: "" }, word);
    expect(input).toMatchObject({
      audioAssetId: "a1",
      imageAssetIds: ["i1"],
      primaryImageAssetId: "i1",
      visual: { kind: "emoji", value: "🍎" },
      notes: null,
    });
  });

  it("starts new words with no assets", () => {
    expect(wordInputFrom(formValuesFrom())).toMatchObject({
      audioAssetId: null,
      imageAssetIds: [],
      visual: null,
    });
  });
});

describe("statusAfterEdit", () => {
  const original = { value: "Chount", verificationStatus: "legacy" as const };

  it("marks an edited form unverified and restores the stored status when reverted", () => {
    expect(statusAfterEdit("Chountt", original)).toBe("unverified");
    expect(statusAfterEdit(" Chount ", original)).toBe("legacy");
    expect(statusAfterEdit("new", undefined)).toBe("unverified");
  });
});
