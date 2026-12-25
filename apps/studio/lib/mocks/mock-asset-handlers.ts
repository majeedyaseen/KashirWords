/**
 * MOCK ONLY. Asset endpoints of contracts/openapi.yaml for STUDIO_API_MODE=mock.
 * upload-intents returns a same-origin URL served by app/api/mock-storage (an in-memory stand-in
 * for presigned object-storage URLs; relative, unlike the real absolute URI). `complete` really
 * checks the stored bytes: size, SHA-256, magic bytes, MP3 frames, image dimensions — so
 * checksum failures can be exercised end to end. Not a reference implementation of the backend.
 */
import { createHash, randomBytes } from "node:crypto";

import { http } from "msw";

import type {
  Asset,
  AssetPage,
  AssetUpdate,
  UploadIntent,
  UploadIntentInput,
} from "@/lib/api/types";
import { imageDimensions, mp3DurationMs, sniffMime } from "@/lib/assets/media";
import { ACCEPTED_MIME_TYPES, MAX_ASSET_BYTES, MAX_IMAGE_SIDE } from "@/lib/assets/policy";

import { recordAudit } from "./mock-audit";
import { mockStore } from "./mock-content-store";
import { userForAccessToken } from "./mock-handlers";
import { error, issue, page, unauthorized, unprocessable } from "./mock-responses";

export const MOCK_STORAGE_PATH = "/api/mock-storage";

const invalid = (field: string, message: string) => unprocessable([issue(field, message, "asset")]);

/** The headers the backend signs into the upload URL; storage refuses a PUT without them. */
export const mockUploadHeaders = ({ mimeType, sha256 }: Asset): Record<string, string> => ({
  "Content-Type": mimeType,
  "x-amz-checksum-sha256": Buffer.from(sha256, "hex").toString("base64"),
});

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
      return Response.json(page(assets, params) satisfies AssetPage);
    }),

    http.get(url("/admin/assets/:id"), ({ request, params }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const asset = mockStore().assets.get(String(params.id));
      return asset
        ? Response.json(asset satisfies Asset)
        : error(404, "not_found", "Asset not found.");
    }),

    http.patch(url("/admin/assets/:id"), async ({ request, params }) => {
      if (!userForAccessToken(request)) return unauthorized();
      const asset = mockStore().assets.get(String(params.id));
      if (!asset) return error(404, "not_found", "Asset not found.");
      const altText = ((await request.json()) as AssetUpdate).altText?.trim() || null;
      if (altText && altText.length > 500) return invalid("altText", "At most 500 characters.");
      const updated: Asset = { ...asset, altText };
      mockStore().assets.set(asset.id, updated);
      recordAudit(request, "asset.updated", "asset", asset.id, asset, updated);
      return Response.json(updated satisfies Asset);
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
        originalFilename: input.originalFilename ?? null,
        durationMs: null,
        width: null,
        height: null,
        altText: input.altText ?? null,
        status: "pendingUpload",
        deliveryUrl: null,
        failureReasons: [],
        createdAt: new Date().toISOString(),
      };
      const token = randomBytes(16).toString("hex");
      store.assets.set(asset.id, asset);
      store.uploadTokens.set(asset.id, token);
      return Response.json(
        {
          asset,
          uploadUrl: `${MOCK_STORAGE_PATH}/${asset.id}?token=${token}`,
          uploadMethod: "PUT",
          uploadHeaders: mockUploadHeaders(asset),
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
      if (asset.status === "ready") return Response.json(asset satisfies Asset);
      if (asset.status === "failed")
        return error(409, "conflict", "This upload failed. Start a new upload.");
      const verified = verifyUpload(asset, store.blobs.get(asset.id));
      store.uploadTokens.delete(asset.id);
      if (verified.status !== "ready") store.blobs.delete(asset.id);
      store.assets.set(asset.id, verified);
      recordAudit(
        request,
        verified.status === "ready" ? "asset.verified" : "asset.failed",
        "asset",
        asset.id,
        asset,
        verified,
      );
      return Response.json(verified satisfies Asset);
    }),
  ];
}
