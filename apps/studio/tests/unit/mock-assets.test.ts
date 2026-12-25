// @vitest-environment node
import { createHash } from "node:crypto";

import { beforeEach, describe, expect, it } from "vitest";

import { createApiClient } from "@/lib/api/client";
import type { Asset, UploadIntent } from "@/lib/api/types";
import { signIn } from "@/lib/auth/flows";
import { MOCK_PASSWORD } from "@/lib/mocks/mock-accounts";
import { mockStore, resetMockStore } from "@/lib/mocks/mock-content-store";
import { createMockFetch } from "@/lib/mocks/mock-fetch";

import { mp3Bytes, mp3DurationOf, pngBytes } from "../fixtures/media";
import { uuidV5 } from "../fixtures/uuid";

const BASE = "http://localhost:8080/v1";
const client = createApiClient({
  baseUrl: BASE,
  fetch: createMockFetch(BASE, { accessTtlSeconds: 900 }),
});
const sha = (bytes: Uint8Array) => createHash("sha256").update(bytes).digest("hex");

let headers: Record<string, string>;
beforeEach(async () => {
  resetMockStore();
  const session = await signIn(client, {
    email: "editor@mock.kashirwords.test",
    password: MOCK_PASSWORD,
  });
  headers = { Authorization: `Bearer ${session.accessToken}` };
});

async function intentFor(bytes: Uint8Array, extra: Partial<Parameters<typeof body>[0]> = {}) {
  const { data, response } = await client.POST("/admin/assets/upload-intents", {
    headers,
    body: body({ bytes, ...extra }),
  });
  return { data: data as UploadIntent, response };
}

function body(o: {
  bytes: Uint8Array;
  kind?: "audio" | "image";
  mimeType?: "audio/mpeg" | "image/png";
  replacesAssetId?: string | null;
  sha256?: string;
  byteSize?: number;
}) {
  return {
    kind: o.kind ?? "audio",
    mimeType: o.mimeType ?? "audio/mpeg",
    byteSize: o.byteSize ?? o.bytes.length,
    sha256: o.sha256 ?? sha(o.bytes),
    replacesAssetId: o.replacesAssetId ?? null,
  };
}

/** Stands in for the browser PUT to the mock storage route. */
function store(assetId: string, bytes: Uint8Array) {
  mockStore().blobs.set(assetId, bytes);
}

async function complete(id: string): Promise<Asset> {
  const { data } = await client.POST("/admin/assets/{id}/complete", {
    headers,
    params: { path: { id } },
  });
  return data as Asset;
}

describe("mock asset API", () => {
  it("lists the 61 legacy recordings with their real size and SHA-256", async () => {
    const { data } = await client.GET("/admin/assets", {
      headers,
      params: { query: { kind: "audio" } },
    });
    expect(data!.items).toHaveLength(50);
    const rest = await client.GET("/admin/assets", {
      headers,
      params: { query: { kind: "audio", cursor: data!.nextCursor! } },
    });
    expect(rest.data).toMatchObject({ nextCursor: null });
    expect(rest.data!.items).toHaveLength(11);
    const wolf = mockStore().assets.get(uuidV5("asset:SoundResource/Animals/wolf.mp3"))!;
    expect(wolf.byteSize).toBe(31844);
    expect(wolf.sha256.startsWith("64f9328a4039")).toBe(true);
  });

  it("requires a session and validates the intent", async () => {
    const anonymous = await client.POST("/admin/assets/upload-intents", {
      body: body({ bytes: mp3Bytes(2) }),
    });
    expect(anonymous.response.status).toBe(401);
    const wrongType = await intentFor(mp3Bytes(2), { mimeType: "image/png" });
    expect(wrongType.response.status).toBe(422);
    const tooBig = await intentFor(mp3Bytes(2), { byteSize: 6_000_000 });
    expect(tooBig.response.status).toBe(422);
  });

  it("verifies a good upload: ready, duration, delivery URL, pending count", async () => {
    const bytes = mp3Bytes(40);
    const { data } = await intentFor(bytes);
    expect(data.asset.status).toBe("pendingUpload");
    expect(data.uploadUrl).toMatch(/^\/api\/mock-storage\/.+\?token=[0-9a-f]{32}$/);
    expect(data.uploadHeaders).toEqual({
      "Content-Type": "audio/mpeg",
      "x-amz-checksum-sha256": createHash("sha256").update(bytes).digest("base64"),
    });
    const dashboard = await client.GET("/admin/dashboard", { headers });
    expect(dashboard.data?.assetsPendingCount).toBe(1);
    store(data.asset.id, bytes);
    const done = await complete(data.asset.id);
    expect(done).toMatchObject({ status: "ready", durationMs: mp3DurationOf(40), version: 1 });
    expect(done.deliveryUrl).toBe(`/api/mock-storage/${data.asset.id}`);
  });

  it("fails the checksum when the stored bytes differ from what was declared", async () => {
    const bytes = mp3Bytes(40);
    const { data } = await intentFor(bytes);
    const tampered = bytes.slice();
    tampered[1000] = 0x01;
    store(data.asset.id, tampered);
    const done = await complete(data.asset.id);
    expect(done.status).toBe("failed");
    expect(done.failureReasons).toEqual(["checksum_mismatch"]);
    expect(mockStore().blobs.has(data.asset.id)).toBe(false);
  });

  it("reports missing objects, size and type mismatches", async () => {
    const missing = await intentFor(mp3Bytes(5));
    expect((await complete(missing.data.asset.id)).failureReasons).toEqual(["object_missing"]);

    const text = new TextEncoder().encode("this is not an mp3 file at all");
    const fake = await intentFor(text);
    store(fake.data.asset.id, text);
    expect((await complete(fake.data.asset.id)).failureReasons).toEqual(["mime_mismatch"]);

    const short = await intentFor(mp3Bytes(10), { byteSize: 9999 });
    store(short.data.asset.id, mp3Bytes(10));
    expect((await complete(short.data.asset.id)).failureReasons).toContain("size_mismatch");
  });

  it("reads image dimensions and rejects images over 4096 px", async () => {
    const small = pngBytes(4, 3);
    const ok = await intentFor(small, { kind: "image", mimeType: "image/png" });
    store(ok.data.asset.id, small);
    expect(await complete(ok.data.asset.id)).toMatchObject({
      status: "ready",
      width: 4,
      height: 3,
    });

    const wide = pngBytes(4100, 1);
    const big = await intentFor(wide, { kind: "image", mimeType: "image/png" });
    store(big.data.asset.id, wide);
    expect((await complete(big.data.asset.id)).failureReasons).toEqual(["dimensions_too_large"]);
  });

  it("replaces by creating a new version, leaving the old asset untouched", async () => {
    const legacyId = uuidV5("asset:SoundResource/Animals/wolf.mp3");
    const before = { ...mockStore().assets.get(legacyId)! };
    const bytes = mp3Bytes(20);
    const { data } = await intentFor(bytes, { replacesAssetId: legacyId });
    store(data.asset.id, bytes);
    const done = await complete(data.asset.id);
    expect(done).toMatchObject({ version: 2, replacesAssetId: legacyId, status: "ready" });
    expect(mockStore().assets.get(legacyId)).toEqual(before);
    expect(done.id).not.toBe(legacyId);
  });

  it("edits alt text without touching the file, and refuses to retry a failed upload", async () => {
    const bytes = pngBytes(2, 2);
    const { data } = await intentFor(bytes, { kind: "image", mimeType: "image/png" });
    const id = data.asset.id;
    expect((await complete(id)).status).toBe("failed");
    const again = await client.POST("/admin/assets/{id}/complete", {
      headers,
      params: { path: { id } },
    });
    expect(again.response.status).toBe(409);
    const params = { path: { id } };
    await client.PATCH("/admin/assets/{id}", { headers, params, body: { altText: " A bear " } });
    const { data: stored } = await client.GET("/admin/assets/{id}", { headers, params });
    expect(stored).toMatchObject({ altText: "A bear", sha256: data.asset.sha256, version: 1 });
  });

  it("only lets words reference ready assets of the right kind", async () => {
    const wordId = uuidV5("word:animals.wolf");
    const word = mockStore().words.get(wordId)!;
    const bytes = pngBytes(2, 2);
    const pending = await intentFor(bytes, { kind: "image", mimeType: "image/png" });
    const patch = (imageAssetIds: string[], revision: number) =>
      client.PATCH("/admin/words/{id}", {
        headers,
        params: { path: { id: wordId }, header: { "If-Match": `"${revision}"` } },
        body: {
          ...word,
          status: undefined,
          imageAssetIds,
          primaryImageAssetId: imageAssetIds[0] ?? null,
        },
      });
    expect((await patch([pending.data.asset.id], word.revision)).response.status).toBe(422);
    store(pending.data.asset.id, bytes);
    await complete(pending.data.asset.id);
    const saved = await patch([pending.data.asset.id], word.revision);
    expect(saved.response.status).toBe(200);
    expect(saved.data?.primaryImageAssetId).toBe(pending.data.asset.id);
  });
});
