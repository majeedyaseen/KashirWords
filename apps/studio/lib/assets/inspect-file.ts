import type { AssetKind } from "@/lib/api/types";

import { imageDimensions, sniffMime } from "./media";
import {
  ACCEPTED_MIME_TYPES,
  MAX_ASSET_BYTES,
  MAX_IMAGE_SIDE,
  isAcceptedMime,
  type AcceptedMimeType,
} from "./policy";
import { formatBytes } from "./format";

export interface InspectedFile {
  mimeType: AcceptedMimeType;
  byteSize: number;
  sha256: string;
  width?: number;
  height?: number;
}

export type InspectionResult =
  { ok: true; file: InspectedFile } | { ok: false; problems: string[] };

export async function sha256Hex(data: BufferSource): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", data);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

/**
 * Reads the file in the browser: real type from magic bytes, size, image dimensions and SHA-256.
 * The checksum is what the API later verifies against the uploaded object.
 */
export async function inspectFile(file: File, kind: AssetKind): Promise<InspectionResult> {
  const bytes = new Uint8Array(await file.arrayBuffer());
  const problems: string[] = [];
  const sniffed = sniffMime(bytes);
  const label = kind === "audio" ? "an MP3 file" : "a PNG, JPEG or WebP image";

  if (bytes.length === 0) problems.push("The file is empty.");
  if (bytes.length > MAX_ASSET_BYTES)
    problems.push(`The file is ${formatBytes(bytes.length)}; the limit is 5 MB.`);
  if (!sniffed || !isAcceptedMime(kind, sniffed)) {
    problems.push(
      `This is not ${label}${sniffed ? ` (it looks like ${sniffed})` : ""}. Accepted: ${ACCEPTED_MIME_TYPES[kind].join(", ")}.`,
    );
  }
  let dimensions: { width: number; height: number } | null = null;
  if (kind === "image" && sniffed && isAcceptedMime("image", sniffed)) {
    dimensions = imageDimensions(bytes, sniffed);
    if (!dimensions) problems.push("The image's dimensions could not be read.");
    else if (dimensions.width > MAX_IMAGE_SIDE || dimensions.height > MAX_IMAGE_SIDE)
      problems.push(
        `The image is ${dimensions.width}×${dimensions.height} px; the limit is ${MAX_IMAGE_SIDE} px per side.`,
      );
  }
  if (problems.length || !sniffed || !isAcceptedMime(kind, sniffed)) return { ok: false, problems };

  return {
    ok: true,
    file: {
      mimeType: sniffed,
      byteSize: bytes.length,
      sha256: await sha256Hex(bytes),
      ...(dimensions ?? {}),
    },
  };
}
