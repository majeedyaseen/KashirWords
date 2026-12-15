/**
 * MOCK ONLY. In-memory content store behind the opt-in mock API (STUDIO_API_MODE=mock).
 * Seeded with the verbatim legacy values from docs/CONTENT_INVENTORY.md and ADR-0003 IDs.
 * Kept on globalThis so every server bundle in the process sees the same data; lost on restart.
 */
import { createHash } from "node:crypto";

import type { Asset, Category, Word } from "@/lib/api/types";

import { LEGACY_LESSONS, LEGACY_UNITS, LEGACY_WORDS } from "./fixtures/legacy-content";

/** ADR-0003 namespace. */
const SEED_NAMESPACE = "90626f4a-f67a-45bd-aac6-bec0b6a517c2";
const SEEDED_AT = "2026-12-16T00:00:00.000Z";

/** RFC 9562 UUIDv5 (SHA-1, name-based). */
export function uuidV5(name: string, namespace = SEED_NAMESPACE): string {
  const ns = Buffer.from(namespace.replace(/-/g, ""), "hex");
  const hash = createHash("sha1").update(ns).update(name, "utf8").digest();
  hash[6] = (hash[6]! & 0x0f) | 0x50;
  hash[8] = (hash[8]! & 0x3f) | 0x80;
  const hex = hash.subarray(0, 16).toString("hex");
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}

export interface MockContentStore {
  words: Map<string, Word>;
  categories: Map<string, Category>;
  lessonCount: number;
  /** Words/categories created or edited since the seed (drives draftChangeCount). */
  changed: Set<string>;
  /** Newest first. Legacy recordings have real sizes/SHA-256 but no bytes in the mock. */
  assets: Map<string, Asset>;
  /** Uploaded bytes (mock object storage), by asset id. */
  blobs: Map<string, Uint8Array>;
  /** One-time tokens standing in for presigned-URL signatures, by asset id. */
  uploadTokens: Map<string, string>;
}

function seed(): MockContentStore {
  const categories = new Map<string, Category>();
  LEGACY_UNITS.forEach((unit, index) => {
    const id = uuidV5(`category:${unit.key}`);
    categories.set(id, {
      id,
      legacyKey: unit.key,
      title: unit.title,
      description: null,
      themeKey: null,
      illustrationAssetId: null,
      sortOrder: (index + 1) * 10,
      status: "published",
    });
  });

  const words = new Map<string, Word>();
  const assets = new Map<string, Asset>();
  for (const legacy of LEGACY_WORDS) {
    const audioId = uuidV5(`asset:${legacy.audioPath}`);
    assets.set(audioId, {
      id: audioId,
      kind: "audio",
      mimeType: "audio/mpeg",
      byteSize: legacy.audioBytes,
      sha256: legacy.audioSha256,
      version: 1,
      replacesAssetId: null,
      durationMs: legacy.audioDurationMs,
      width: null,
      height: null,
      altText: null,
      status: "ready",
      deliveryUrl: null,
      failureReasons: [],
    });
    const id = uuidV5(`word:${legacy.legacyKey}`);
    words.set(id, {
      id,
      legacyKey: legacy.legacyKey,
      schemaVersion: 1,
      status: "published",
      writtenForms: [{ script: "Latn", value: legacy.roman, verificationStatus: "legacy" }],
      translations: [{ language: "en", value: legacy.english }],
      notes: null,
      categoryIds: [uuidV5(`category:${legacy.unit}`)],
      audioAssetId: audioId,
      imageAssetIds: [],
      primaryImageAssetId: null,
      visual: { kind: legacy.visual.kind, value: legacy.visual.value },
      revision: 1,
      updatedAt: SEEDED_AT,
    });
  }

  return {
    words,
    categories,
    lessonCount: LEGACY_LESSONS.length,
    changed: new Set(),
    assets,
    blobs: new Map(),
    uploadTokens: new Map(),
  };
}

const globalStore = globalThis as typeof globalThis & { __kwStudioMockStore?: MockContentStore };

export function mockStore(): MockContentStore {
  globalStore.__kwStudioMockStore ??= seed();
  return globalStore.__kwStudioMockStore;
}

/** Tests only. */
export function resetMockStore(): void {
  globalStore.__kwStudioMockStore = seed();
}
