import type { AssetKind } from "@/lib/api/types";

/**
 * Studio-side upload policy (UX only; the backend verifies again on `complete`).
 * Source: docs/BACKEND_IMPLEMENTATION.md — MP3 ≤ 5 MB; PNG/JPEG/WebP ≤ 5 MB, ≤ 4096 px per side.
 * "5 MB" is read as 5,000,000 bytes so the Studio is never more permissive than the API.
 */
export const MAX_ASSET_BYTES = 5_000_000;
export const MAX_IMAGE_SIDE = 4096;

export const ACCEPTED_MIME_TYPES = {
  audio: ["audio/mpeg"],
  image: ["image/png", "image/jpeg", "image/webp"],
} as const satisfies Record<AssetKind, readonly string[]>;

export type AcceptedMimeType = (typeof ACCEPTED_MIME_TYPES)[AssetKind][number];

/** For the file picker only; the real check reads the file's bytes. */
export const ACCEPT_ATTRIBUTE: Record<AssetKind, string> = {
  audio: "audio/mpeg,.mp3",
  image: "image/png,image/jpeg,image/webp,.png,.jpg,.jpeg,.webp",
};

export function isAcceptedMime(kind: AssetKind, mime: string): mime is AcceptedMimeType {
  return (ACCEPTED_MIME_TYPES[kind] as readonly string[]).includes(mime);
}

/** Human text for the backend's `failureReasons` codes; unknown codes are shown as given. */
export const FAILURE_REASON_TEXT: Record<string, string> = {
  checksum_mismatch:
    "The uploaded file's SHA-256 checksum does not match. The file changed in transit.",
  size_mismatch: "The uploaded file's size does not match what was declared.",
  mime_mismatch: "The file's contents are not the declared type.",
  object_missing: "No uploaded file was found. Try uploading again.",
  unreadable_audio: "The audio could not be read as MP3.",
  unreadable_image: "The image could not be read.",
  dimensions_too_large: `The image is larger than ${MAX_IMAGE_SIDE} px on one side.`,
  too_large: "The file is larger than 5 MB.",
};

export function failureReasonText(code: string): string {
  return FAILURE_REASON_TEXT[code] ?? code;
}
