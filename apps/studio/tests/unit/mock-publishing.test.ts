// @vitest-environment node
import { beforeEach, describe, expect, it } from "vitest";

import { createApiClient } from "@/lib/api/client";
import type { ValidationReport } from "@/lib/api/types";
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
const as = async (who: "editor" | "publisher") => {
  const session = await signIn(client, {
    email: `${who}@mock.kashirwords.test`,
    password: MOCK_PASSWORD,
  });
  return { Authorization: `Bearer ${session.accessToken}` };
};
const appleId = uuidV5("word:fruits.apple");

async function editApple(changes: object) {
  const word = mockStore().words.get(appleId)!;
  const { response } = await client.PATCH("/admin/words/{id}", {
    headers: await as("publisher"),
    params: { path: { id: appleId }, header: { "If-Match": `"${word.revision}"` } },
    body: { ...word, status: undefined, ...changes },
  });
  expect(response.status).toBe(200);
}
const validate = async () =>
  (await client.POST("/admin/content/validate", { headers: await as("editor") })).data!;
const publish = async (body: { notes: string; expectedDraftRevision?: number }) =>
  client.POST("/admin/content/publish", { headers: await as("publisher"), body });

beforeEach(() => resetMockStore());

describe("mock publishing", () => {
  it("finds the seed valid; editors may check but not publish or roll back", async () => {
    expect(await validate()).toMatchObject({ valid: true });
    const headers = await as("editor");
    const refused = await client.POST("/admin/content/publish", { headers, body: { notes: "x" } });
    expect(refused.response.status).toBe(403);
    const rollback = await client.POST("/admin/content/publications/{version}/rollback", {
      headers,
      params: { path: { version: 1 } },
      body: { notes: "x" },
    });
    expect(rollback.response.status).toBe(403);
    expect((await client.GET("/admin/audit-log", { headers })).response.status).toBe(403);
  });

  it("blocks on incomplete reachable words and only warns about unreachable ones", async () => {
    await editApple({ audioAssetId: null });
    await client.POST("/admin/words", {
      headers: await as("editor"),
      body: {
        writtenForms: [],
        translations: [{ language: "en", value: "Loose" }],
        categoryIds: [],
      },
    });
    const report = await validate();
    expect(report.valid).toBe(false);
    expect(report.issues[0]).toMatchObject({
      severity: "error",
      code: "missing_audio",
      entityId: appleId,
    });
    expect(report.issues.slice(1).map((i) => [i.severity, i.code])).toEqual([
      ["warning", "missing_written_form"],
      ["warning", "missing_audio"],
    ]);
    const refused = await publish({ notes: "x" });
    expect(refused.response.status).toBe(422);
    expect(refused.error as ValidationReport).toMatchObject({ valid: false });
    expect(mockStore().publications).toHaveLength(1);
  });

  it("publishes the checked draft, then rolls back without touching the draft", async () => {
    await editApple({
      notes: "for reviewers",
      translations: [{ language: "en", value: "Apples" }],
    });
    const { draftRevision } = await validate();
    const stale = await publish({ notes: "x", expectedDraftRevision: draftRevision - 1 });
    expect(stale.response.status).toBe(409);
    expect(stale.error).toMatchObject({ code: "draft_changed" });

    const v2 = await publish({ notes: " Plural ", expectedDraftRevision: draftRevision });
    expect(v2.data).toMatchObject({ version: 2, notes: "Plural", isActive: true });
    expect(mockStore().words.get(appleId)).toMatchObject({ status: "published", revision: 2 });
    expect((await validate()).draftRevision).toBe(draftRevision);

    const v3 = await client.POST("/admin/content/publications/{version}/rollback", {
      headers: await as("publisher"),
      params: { path: { version: 1 } },
      body: { notes: "Undo" },
    });
    expect(v3.data).toMatchObject({ version: 3, rolledBackFromVersion: 1 });
    // Learners have "Apple" again, so the edited draft is a draft change once more.
    expect(mockStore().words.get(appleId)).toMatchObject({
      status: "draft",
      translations: [{ language: "en", value: "Apples" }],
    });
    const history = await client.GET("/admin/content/publications", {
      headers: await as("editor"),
    });
    expect(history.data!.map((p) => [p.version, p.isActive])).toEqual([
      [3, true],
      [2, false],
      [1, false],
    ]);
  });

  it("records who changed which fields", async () => {
    await editApple({ notes: "Check this" });
    await publish({ notes: "Release" });
    const headers = await as("publisher");
    const { data } = await client.GET("/admin/audit-log", { headers });
    expect(data!.items.map((e) => e.action)).toEqual([
      "publication.published",
      "word.updated",
      "publication.published",
    ]);
    expect(data!.items[1]).toMatchObject({
      actor: { email: "publisher@mock.kashirwords.test" },
      before: { notes: null, status: "published" },
      after: { notes: "Check this", status: "draft" },
    });
    const words = await client.GET("/admin/audit-log", {
      headers,
      params: { query: { entityType: "word", entityId: appleId } },
    });
    expect(words.data!.items).toHaveLength(1);
  });
});
