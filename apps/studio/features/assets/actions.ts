"use server";

import { z } from "zod";

import { failureFrom, type ActionResult } from "@/features/shared/action-result";
import { completeAsset, createUploadIntent } from "@/lib/api/admin";
import type { Asset } from "@/lib/api/types";
import { requireSession } from "@/lib/auth/dal";
import { ACCEPTED_MIME_TYPES, MAX_ASSET_BYTES } from "@/lib/assets/policy";

const intentSchema = z
  .object({
    kind: z.enum(["audio", "image"]),
    mimeType: z.enum([...ACCEPTED_MIME_TYPES.audio, ...ACCEPTED_MIME_TYPES.image]),
    byteSize: z.number().int().min(1).max(MAX_ASSET_BYTES),
    sha256: z.string().regex(/^[a-f0-9]{64}$/),
    replacesAssetId: z.uuid().nullable().optional(),
  })
  .refine((v) => (ACCEPTED_MIME_TYPES[v.kind] as readonly string[]).includes(v.mimeType), {
    message: "File type does not match the asset kind.",
  });

export interface UploadTarget {
  assetId: string;
  uploadUrl: string;
  uploadMethod: string;
  uploadHeaders: Record<string, string>;
}

/** Step 1: register the upload with the API and get a presigned URL for the browser. */
export async function requestUploadAction(input: unknown): Promise<ActionResult<UploadTarget>> {
  await requireSession();
  const parsed = intentSchema.safeParse(input);
  if (!parsed.success)
    return { ok: false, kind: "validation", message: "This file cannot be uploaded." };
  try {
    const intent = await createUploadIntent(parsed.data);
    return {
      ok: true,
      data: {
        assetId: intent.asset.id,
        uploadUrl: intent.uploadUrl,
        uploadMethod: intent.uploadMethod,
        uploadHeaders: intent.uploadHeaders,
      },
    };
  } catch (error) {
    return failureFrom(error);
  }
}

/** Step 3: ask the API to verify the uploaded object (size, SHA-256, real type). */
export async function completeUploadAction(assetId: string): Promise<ActionResult<Asset>> {
  await requireSession();
  if (!z.uuid().safeParse(assetId).success)
    return { ok: false, kind: "validation", message: "Unknown asset." };
  try {
    // No revalidatePath: it would refresh the open editor and discard unsaved form state.
    // The assets page is rendered per request, so it is never stale.
    const asset = await completeAsset(assetId);
    return { ok: true, data: asset };
  } catch (error) {
    return failureFrom(error);
  }
}
