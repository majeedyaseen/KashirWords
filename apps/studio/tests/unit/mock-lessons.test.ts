// @vitest-environment node
import { beforeEach, describe, expect, it } from "vitest";

import { createApiClient } from "@/lib/api/client";
import type { LearningPathInput, LessonInput } from "@/lib/api/types";
import { signIn } from "@/lib/auth/flows";
import { MOCK_PASSWORD } from "@/lib/mocks/mock-accounts";
import { resetMockStore } from "@/lib/mocks/mock-content-store";
import { createMockFetch } from "@/lib/mocks/mock-fetch";

import { uuidV5 } from "../fixtures/uuid";

const BASE = "http://localhost:8080/v1";
const client = createApiClient({
  baseUrl: BASE,
  fetch: createMockFetch(BASE, { accessTtlSeconds: 900 }),
});
let headers: Record<string, string>;

beforeEach(async () => {
  resetMockStore();
  const session = await signIn(client, {
    email: "editor@mock.kashirwords.test",
    password: MOCK_PASSWORD,
  });
  headers = { Authorization: `Bearer ${session.accessToken}` };
});

const input = (overrides: Partial<LessonInput> = {}): LessonInput => ({
  title: "Test lesson",
  wordIds: [uuidV5("word:fruits.apple")],
  exerciseSequence: [{ type: "wordDiscovery", questionCount: 3, difficulty: "beginner" }],
  entitlement: "free",
  ...overrides,
});

describe("mock lessons", () => {
  it("seeds the 12 legacy lessons with exercises and permanent IDs", async () => {
    const { data } = await client.GET("/admin/lessons", { headers });
    expect(data).toHaveLength(12);
    const first = data!.find((l) => l.legacyKey === "vegetables-1")!;
    expect(first.id).toBe(uuidV5("lesson:vegetables-1"));
    expect(first.wordIds[0]).toBe(uuidV5("word:vegetables.brinjal"));
    expect(first.categoryId).toBe(uuidV5("category:vegetables"));
    expect(data!.every((l) => l.exerciseSequence.length > 0)).toBe(true);
  });

  it("serves the legacy reward economy without auth", async () => {
    const { data } = await client.GET("/config/rewards");
    expect(data).toMatchObject({
      xpPerCorrect: 10,
      perfectLessonBonus: 15,
    });
    expect(data!.starThresholds).toHaveLength(3);
  });

  it("creates drafts, validates limits and references, and bumps revisions", async () => {
    const created = await client.POST("/admin/lessons", { headers, body: input() });
    expect(created.response.status).toBe(201);
    expect(created.data).toMatchObject({ status: "draft", revision: 1, entitlement: "free" });
    const dashboard = await client.GET("/admin/dashboard", { headers });
    expect(dashboard.data?.lessonCount).toBe(13);

    const bad = await client.POST("/admin/lessons", {
      headers,
      body: input({
        title: "",
        wordIds: ["00000000-0000-4000-8000-000000000000"],
        exerciseSequence: [
          {
            type: "wordRecognition",
            questionCount: 21,
            difficulty: "beginner",
            answerChoiceCount: 7,
          },
        ],
      }),
    });
    expect(bad.response.status).toBe(422);
    expect(
      (bad.error as unknown as { details: { field: string }[] }).details.map((d) => d.field),
    ).toEqual([
      "title",
      "wordIds[0]",
      "exerciseSequence[0].questionCount",
      "exerciseSequence[0].answerChoiceCount",
    ]);

    const updated = await client.PATCH("/admin/lessons/{id}", {
      headers,
      params: { path: { id: created.data!.id }, header: { "If-Match": '"1"' } },
      body: input({ title: "Renamed" }),
    });
    const stale = await client.PATCH("/admin/lessons/{id}", {
      headers,
      params: { path: { id: created.data!.id }, header: { "If-Match": '"1"' } },
      body: input({ title: "Too late" }),
    });
    expect(stale.response.status).toBe(412);
    expect(updated.data).toMatchObject({ title: "Renamed", revision: 2 });
  });
});

describe("mock learning paths", () => {
  const get = async () => (await client.GET("/admin/learning-paths", { headers })).data!;

  it("seeds the legacy course as one path with six units in order", async () => {
    const [path] = await get();
    expect(path).toMatchObject({ id: uuidV5("course:kashmiri-basics"), title: "Kashmiri Basics" });
    expect(path!.units.map((u) => u.title)).toEqual([
      "Vegetables",
      "Family",
      "Numbers",
      "Fruits",
      "Colors",
      "Animals",
    ]);
  });

  it("replaces one path with its revision and rejects invalid structures", async () => {
    const [path] = await get();
    const body: LearningPathInput = {
      title: path!.title,
      units: structuredClone(path!.units).reverse(),
    };
    body.units[0]!.locationKey = "wularLake";
    body.units.push({ title: "New", categoryId: path!.units[0]!.categoryId, lessonIds: [] });
    const put = (revision: number, input: LearningPathInput) =>
      client.PUT("/admin/learning-paths/{id}", {
        headers,
        params: { path: { id: path!.id }, header: { "If-Match": `"${revision}"` } },
        body: input,
      });
    const saved = await put(1, body);
    expect(saved.data).toMatchObject({ revision: 2, status: "draft" });
    expect(saved.data!.units[0]).toMatchObject({ title: "Animals", locationKey: "wularLake" });
    expect(saved.data!.units.at(-1)).toMatchObject({ title: "New", sortOrder: 6 });
    expect((await put(1, body)).response.status).toBe(412);

    const broken = structuredClone(body);
    broken.units[1]!.lessonIds.push(broken.units[0]!.lessonIds[0]!);
    broken.units[3]!.categoryId = "00000000-0000-4000-8000-000000000000";
    const rejected = await put(2, broken);
    expect(rejected.response.status).toBe(422);
    expect(rejected.error?.details?.map((d) => d.field)).toEqual([
      "units[1].lessonIds[2]",
      "units[3].categoryId",
    ]);
    expect((await get())[0]!.revision).toBe(2);
  });
});
