// @vitest-environment node
import { beforeEach, describe, expect, it } from "vitest";

import { createApiClient } from "@/lib/api/client";
import type { LearningPath, LessonInput } from "@/lib/api/types";
import { signIn } from "@/lib/auth/flows";
import { LEGACY_COURSE, LEGACY_REWARDS } from "@/lib/mocks/fixtures/legacy-content";
import { MOCK_PASSWORD } from "@/lib/mocks/mock-accounts";
import { mockStore, resetMockStore, uuidV5 } from "@/lib/mocks/mock-content-store";
import { createMockFetch } from "@/lib/mocks/mock-fetch";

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
  ...overrides,
});

describe("mock lessons", () => {
  it("seeds the 12 legacy lessons with curriculum.json's word order and no invented exercises", async () => {
    const { data } = await client.GET("/admin/lessons", { headers });
    expect(data).toHaveLength(12);
    const first = data!.find((l) => l.legacyKey === "vegetables-1")!;
    expect(first.id).toBe(uuidV5("lesson:vegetables-1"));
    expect(first.wordIds).toEqual(
      LEGACY_COURSE.units[0].lessons[0].wordKeys.map((k) => uuidV5(`word:${k}`)),
    );
    expect(first.categoryId).toBe(uuidV5("category:vegetables"));
    expect(data!.every((l) => l.exerciseSequence.length === 0)).toBe(true);
  });

  it("serves the legacy reward economy without auth", async () => {
    const { data } = await client.GET("/config/rewards");
    expect(data).toMatchObject({
      xpPerCorrect: LEGACY_REWARDS.xpPerCorrect,
      perfectLessonBonus: LEGACY_REWARDS.perfectLessonBonus,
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
      params: { path: { id: created.data!.id } },
      body: input({ title: "Renamed" }),
    });
    expect(updated.data).toMatchObject({ title: "Renamed", revision: 2 });
  });
});

describe("mock learning paths", () => {
  const get = async () => (await client.GET("/admin/learning-paths", { headers })).data!;

  it("seeds the legacy course as one path with six units in order", async () => {
    const [path] = await get();
    expect(path).toMatchObject({
      id: uuidV5("course:kashmiri-basics"),
      title: LEGACY_COURSE.title,
    });
    expect(path!.units.map((u) => u.title)).toEqual(LEGACY_COURSE.units.map((u) => u.title));
    expect(path!.units[0]!.lessonIds).toEqual([
      uuidV5("lesson:vegetables-1"),
      uuidV5("lesson:vegetables-2"),
    ]);
  });

  it("replaces the structure with PUT and rejects invalid structures", async () => {
    const paths: LearningPath[] = structuredClone(await get());
    paths[0]!.units.reverse();
    paths[0]!.units.forEach((u, i) => (u.sortOrder = (i + 1) * 10));
    paths[0]!.units[0]!.locationKey = "wularLake";
    const saved = await client.PUT("/admin/learning-paths", { headers, body: paths });
    expect(saved.response.status).toBe(200);
    expect((await get())[0]!.units[0]).toMatchObject({
      title: "Animals",
      locationKey: "wularLake",
    });

    const broken = structuredClone(paths);
    broken[0]!.units[1]!.lessonIds.push(broken[0]!.units[0]!.lessonIds[0]!);
    broken[0]!.units[2]!.locationKey = "Not camel";
    broken[0]!.units[3]!.categoryId = "00000000-0000-4000-8000-000000000000";
    const rejected = await client.PUT("/admin/learning-paths", { headers, body: broken });
    expect(rejected.response.status).toBe(422);
    expect(
      (rejected.error as unknown as { details: { field: string }[] }).details.map((d) => d.field),
    ).toEqual(["[0].units[1].lessonIds[2]", "[0].units[2].locationKey", "[0].units[3].categoryId"]);
    expect(mockStore().learningPaths[0]!.units[2]!.locationKey).toBeNull();
  });
});
