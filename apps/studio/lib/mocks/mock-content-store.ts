/**
 * MOCK ONLY. In-memory content store behind the opt-in mock API (STUDIO_API_MODE=mock).
 * Starts as if the canonical seed (contracts/seed) had just been published as version 1.
 * Kept on globalThis so every server bundle in the process sees the same data; lost on restart.
 */
import type {
  Asset,
  Category,
  ContentPackage,
  LearningPath,
  Lesson,
  Publication,
  RewardConfiguration,
  Word,
} from "@/lib/api/types";

import seedPackage from "./fixtures/seed-package.json";
import seedPublication from "./fixtures/seed-publication.json";

export interface MockContentStore {
  words: Map<string, Word>;
  categories: Map<string, Category>;
  lessons: Map<string, Lesson>;
  learningPaths: Map<string, LearningPath>;
  rewards: RewardConfiguration;
  publications: Publication[];
  /** Legacy recordings have real sizes/SHA-256 but no bytes in the mock. */
  assets: Map<string, Asset>;
  /** Uploaded bytes (mock object storage), by asset id. */
  blobs: Map<string, Uint8Array>;
  /** One-time tokens standing in for presigned-URL signatures, by asset id. */
  uploadTokens: Map<string, string>;
}

const byId = <T extends { id: string }>(items: T[]) => new Map(items.map((i) => [i.id, i]));

function seed(): MockContentStore {
  // JSON imports widen enums to string; a unit test keeps the file identical to the contract's.
  const content = structuredClone(seedPackage) as unknown as ContentPackage;
  return {
    words: byId(content.words),
    categories: byId(content.categories),
    lessons: byId(content.lessons),
    learningPaths: byId(content.learningPaths),
    rewards: content.rewardConfigurations[0]!,
    publications: [structuredClone(seedPublication) as Publication],
    assets: byId(content.assets),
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
