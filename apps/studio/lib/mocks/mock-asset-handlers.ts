/**
 * MOCK ONLY. Asset endpoints of contracts/openapi.yaml for STUDIO_API_MODE=mock.
 * upload-intents returns a same-origin URL served by app/api/mock-storage (an in-memory stand-in
 * for presigned object-storage URLs; relative, unlike the real absolute URI). `complete` really
 * checks the stored bytes: size, SHA-256, magic bytes, MP3 frames, image dimensions — so
 * checksum failures can be exercised end to end. Not a reference implementation of the backend.
 */
import { createHash, randomBytes } from "node:crypto";

import { http } from "msw";

import type { Asset, UploadIntent, UploadIntentInput } from "@/lib/api/types";
import { imageDimensions, mp3DurationMs, sniffMime } from "@/lib/assets/media";
import { ACCEPTED_MIME_TYPES, MAX_ASSET_BYTES, MAX_IMAGE_SIDE } from "@/lib/assets/policy";

import { mockStore } from "./mock-content-store";
import { error, userForAccessToken } from "./mock-handlers";

export const MOCK_STORAGE_PATH = "/api/mock-storage";

function invalid(field: string, message: string) {
  return Response.json(
    {
      code: "validation_failed",
      message: "The upload request is not valid.",
      details: [{ severity: "error", code: "invalid_field", message, field, entityType: "asset" }],
      requestId: "mock",
    },
    { status: 422 },
  );
}

/** What the backend's `complete` checks, applied to the bytes in mock storage. */
export function verifyUpload(asset: Asset, bytes: Uint8Array | undefined): Asset {
  if (!bytes) return { ...asset, status: "failed", failureReasons: ["object_missing"] };
  const reasons: string[] = [];
  if (bytes.length !== asset.byteSize) reasons.push("size_mismatch");
  if (createHash("sha256").update(bytes).digest("hex") !== asset.sha256)
    reasons.push("checksum_mismatch");
  const sniffed = sniffMime(bytes);
  if (sniffed !== asset.mimeType) reasons.push("mime_mismatch");
  let durationMs: number | null = null;
  let dims: { width: number; height: number } | null = null;
  if (asset.kind === "audio" && sniffed === "audio/mpeg") {
    durationMs = mp3DurationMs(bytes);
    if (durationMs === null) reasons.push("unreadable_audio");
  }
  if (asset.kind === "image" && sniffed && sniffed !== "audio/mpeg") {
    dims = imageDimensions(bytes, sniffed);
    if (!dims) reasons.push("unreadable_image");
    else if (dims.width > MAX_IMAGE_SIDE || dims.height > MAX_IMAGE_SIDE)
      reasons.push("dimensions_too_large");
  }
  if (reasons.length) return { ...asset, status: "failed", failureReasons: reasons };
  return {
    ...asset,
    status: "ready",
    failureReasons: [],
    durationMs,
    width: dims?.width ?? null,
    height: dims?.height ?? null,
    deliveryUrl: `${MOCK_STORAGE_PATH}/${asset.id}`,
  };
}

export function createMockAssetHandlers(baseUrl: string) {
  const url = (path: string) => `${baseUrl}${path}`;
  const unauthorized = () => error(401, "unauthorized", "Not signed in.");

  return [
    http.get(url("/admin/assets"), ({ request }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const params = new URL(request.url).searchParams;
      const kind = params.get("kind");
      const status = params.get("status");
      const assets = [...mockStore().assets.values()]
        .reverse()
        .filter((a) => (kind ? a.kind === kind : true))
        .filter((a) => (status ? a.status === status : true));
      return Response.json(assets satisfies Asset[]);
    }),

    http.post(url("/admin/assets/upload-intents"), async ({ request }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const input = (await request.json()) as Partial<UploadIntentInput>;
      const store = mockStore();
      if (input.kind !== "audio" && input.kind !== "image")
        return invalid("kind", "Kind must be audio or image.");
      if (!(ACCEPTED_MIME_TYPES[input.kind] as readonly string[]).includes(input.mimeType ?? ""))
        return invalid("mimeType", `Unsupported type for ${input.kind}.`);
      if (
        !Number.isInteger(input.byteSize) ||
        input.byteSize! < 1 ||
        input.byteSize! > MAX_ASSET_BYTES
      )
        return invalid("byteSize", "Files must be between 1 byte and 5 MB.");
      if (!/^[a-f0-9]{64}$/.test(input.sha256 ?? ""))
        return invalid("sha256", "SHA-256 must be 64 lowercase hex characters.");
      let version = 1;
      if (input.replacesAssetId) {
        const previous = store.assets.get(input.replacesAssetId);
        if (!previous || previous.kind !== input.kind)
          return invalid("replacesAssetId", "The asset being replaced does not exist.");
        version = previous.version + 1;
      }
      const asset: Asset = {
        id: crypto.randomUUID(),
        kind: input.kind,
        mimeType: input.mimeType!,
        byteSize: input.byteSize!,
        sha256: input.sha256!,
        version,
        replacesAssetId: input.replacesAssetId ?? null,
        durationMs: null,
        width: null,
        height: null,
        altText: null,
        status: "pendingUpload",
        deliveryUrl: null,
        failureReasons: [],
      };
      const token = randomBytes(16).toString("hex");
      store.assets.set(asset.id, asset);
      store.uploadTokens.set(asset.id, token);
      return Response.json(
        {
          asset,
          uploadUrl: `${MOCK_STORAGE_PATH}/${asset.id}?token=${token}`,
          uploadMethod: "PUT",
          uploadHeaders: { "Content-Type": asset.mimeType },
          expiresAt: new Date(Date.now() + 15 * 60_000).toISOString(),
        } satisfies UploadIntent,
        { status: 201 },
      );
    }),

    http.post(url("/admin/assets/:id/complete"), ({ request, params }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const store = mockStore();
      const asset = store.assets.get(String(params.id));
      if (!asset) return error(404, "not_found", "Asset not found.");
      if (asset.status !== "pendingUpload") return Response.json(asset satisfies Asset);
      const verified = verifyUpload(asset, store.blobs.get(asset.id));
      store.uploadTokens.delete(asset.id);
      if (verified.status !== "ready") store.blobs.delete(asset.id);
      store.assets.set(asset.id, verified);
      return Response.json(verified satisfies Asset);
    }),
  ];
}
