// @vitest-environment node
import { beforeEach, describe, expect, it } from "vitest";

import { createApiClient } from "@/lib/api/client";
import type { Word, WordInput } from "@/lib/api/types";
import { signIn } from "@/lib/auth/flows";
import { MOCK_PASSWORD } from "@/lib/mocks/mock-accounts";
import { mockStore, resetMockStore } from "@/lib/mocks/mock-content-store";
import { createMockFetch } from "@/lib/mocks/mock-fetch";

import { uuidV5 } from "../fixtures/uuid";

const BASE = "http://localhost:8080/v1";
const client = createApiClient({
  baseUrl: BASE,
  fetch: createMockFetch(BASE, { accessTtlSeconds: 900 }),
});

async function as(email: string) {
  const session = await signIn(client, { email, password: MOCK_PASSWORD });
  return { Authorization: `Bearer ${session.accessToken}` };
}

const input = (overrides: Partial<WordInput> = {}): WordInput => ({
  writtenForms: [],
  translations: [{ language: "en", value: "Test entry" }],
  categoryIds: [],
  ...overrides,
});

beforeEach(() => resetMockStore());

describe("mock content store", () => {
  it("implements RFC 9562 UUIDv5 (standard test vector)", () => {
    expect(uuidV5("www.example.com", "6ba7b810-9dad-11d1-80b4-00c04fd430c8")).toBe(
      "2ed6657d-e927-568b-95e1-2665a8aea6a2",
    );
  });

  it("seeds the 61 legacy words and 6 categories from the content inventory with ADR-0003 IDs", () => {
    const store = mockStore();
    expect(store.words.size).toBe(61);
    expect(store.categories.size).toBe(6);
    const apple = store.words.get(uuidV5("word:fruits.apple"))!;
    expect(apple.writtenForms).toEqual([
      { script: "Latn", value: "Chount", verificationStatus: "legacy" },
    ]);
    expect(apple.translations).toEqual([{ language: "en", value: "Apple" }]);
    expect(apple.categoryIds).toEqual([uuidV5("category:fruits")]);
    expect(apple.audioAssetId).toBe(uuidV5("asset:SoundResource/Fruits/apple.mp3"));
  });
});

describe("mock admin API", () => {
  it("requires a token", async () => {
    expect((await client.GET("/admin/words")).response.status).toBe(401);
  });

  it("reports real counts from the store on the dashboard", async () => {
    const { data } = await client.GET("/admin/dashboard", {
      headers: await as("editor@mock.kashirwords.test"),
    });
    expect(data).toMatchObject({
      wordCount: 61,
      categoryCount: 6,
      lessonCount: 12,
      draftChangeCount: 0,
      activeVersion: 1,
    });
  });

  it("searches, filters and paginates with a cursor", async () => {
    const headers = await as("editor@mock.kashirwords.test");
    const page1 = (await client.GET("/admin/words", { headers, params: { query: { limit: 25 } } }))
      .data!;
    expect(page1.items).toHaveLength(25);
    const page3 = (
      await client.GET("/admin/words", { headers, params: { query: { limit: 25, cursor: "NTA" } } })
    ).data!;
    expect(page3.items).toHaveLength(11);
    expect(page3.nextCursor).toBeNull();

    const search = (
      await client.GET("/admin/words", { headers, params: { query: { q: "chount" } } })
    ).data!;
    expect(search.items.map((w) => w.legacyKey)).toEqual(["fruits.apple"]);
    const fruits = (
      await client.GET("/admin/words", {
        headers,
        params: { query: { categoryId: uuidV5("category:fruits") } },
      })
    ).data!;
    expect(fruits.items).toHaveLength(10);
  });

  it("creates drafts, rejects duplicates (409) and invalid input (422 with field paths)", async () => {
    const headers = await as("editor@mock.kashirwords.test");
    const created = await client.POST("/admin/words", { headers, body: input() });
    expect(created.response.status).toBe(201);
    expect(created.data).toMatchObject({ status: "draft", revision: 1, legacyKey: null });

    const duplicate = await client.POST("/admin/words", {
      headers,
      body: input({
        writtenForms: [{ script: "Latn", value: "chount", verificationStatus: "unverified" }],
      }),
    });
    expect(duplicate.response.status).toBe(409);

    const invalid = await client.POST("/admin/words", {
      headers,
      body: input({ translations: [{ language: "en", value: " " }] }),
    });
    expect(invalid.response.status).toBe(422);
    expect(invalid.error?.details?.[0]?.field).toBe("translations[0].value");
  });

  it("enforces If-Match revisions on PATCH (412) and bumps the revision", async () => {
    const headers = await as("editor@mock.kashirwords.test");
    const id = uuidV5("word:fruits.apple");
    const word = mockStore().words.get(id)!;
    const body: WordInput = { ...word, status: undefined, notes: "Reviewed against source X" };
    const stale = await client.PATCH("/admin/words/{id}", {
      headers,
      params: { path: { id }, header: { "If-Match": '"0"' } },
      body,
    });
    expect(stale.response.status).toBe(412);
    const ok = await client.PATCH("/admin/words/{id}", {
      headers,
      params: { path: { id }, header: { "If-Match": '"1"' } },
      body,
    });
    expect(ok.data).toMatchObject({
      status: "draft",
      revision: 2,
      notes: "Reviewed against source X",
    });
  });

  it("lets only reviewers verify written forms (403 for content editors)", async () => {
    const id = uuidV5("word:fruits.apple");
    const word: Word = mockStore().words.get(id)!;
    const body: WordInput = {
      ...word,
      status: undefined,
      writtenForms: [{ script: "Latn", value: "Chount", verificationStatus: "verified" }],
    };
    const params = { path: { id }, header: { "If-Match": '"1"' } };
    const editor = await client.PATCH("/admin/words/{id}", {
      headers: await as("editor@mock.kashirwords.test"),
      params,
      body,
    });
    expect(editor.response.status).toBe(403);
    const publisher = await client.PATCH("/admin/words/{id}", {
      headers: await as("publisher@mock.kashirwords.test"),
      params,
      body,
    });
    expect(publisher.data?.writtenForms[0]?.verificationStatus).toBe("verified");
  });

  it("creates and updates categories with validation", async () => {
    const headers = await as("superadmin@mock.kashirwords.test");
    expect(
      (await client.POST("/admin/categories", { headers, body: { title: " ", sortOrder: 70 } }))
        .response.status,
    ).toBe(422);
    const created = await client.POST("/admin/categories", {
      headers,
      body: { title: "Kitchen", sortOrder: 70 },
    });
    expect(created.data).toMatchObject({ title: "Kitchen", status: "draft" });
    const archived = await client.PATCH("/admin/categories/{id}", {
      headers,
      params: { path: { id: created.data!.id }, header: { "If-Match": '"1"' } },
      body: { title: "Kitchen", sortOrder: 70, status: "archived" },
    });
    expect(archived.data?.status).toBe("archived");
  });

  it("reorders all categories at once and refuses an incomplete list", async () => {
    const headers = await as("editor@mock.kashirwords.test");
    const ids = [...mockStore().categories.values()].map((c) => c.id);
    const swapped = [ids[1]!, ids[0]!, ...ids.slice(2)];
    const { data } = await client.POST("/admin/categories/reorder", {
      headers,
      body: { categoryIds: swapped },
    });
    expect(data!.map((c) => c.id)).toEqual(swapped);
    expect(data!.map((c) => c.revision)).toEqual([2, 2, 1, 1, 1, 1]);
    const short = await client.POST("/admin/categories/reorder", {
      headers,
      body: { categoryIds: ids.slice(1) },
    });
    expect(short.response.status).toBe(409);
  });

  it("finds duplicate written forms by script, ignoring case and the word being edited", async () => {
    const headers = await as("editor@mock.kashirwords.test");
    const wordId = uuidV5("word:fruits.apple");
    const find = async (query: { script: "Latn" | "Arab"; value: string; excludeId?: string }) =>
      (await client.GET("/admin/words/duplicates", { headers, params: { query } })).data!
        .duplicates;
    expect(await find({ script: "Latn", value: " chount " })).toMatchObject([{ wordId }]);
    expect(await find({ script: "Arab", value: "chount" })).toEqual([]);
    expect(await find({ script: "Latn", value: "chount", excludeId: wordId })).toEqual([]);
  });
});
