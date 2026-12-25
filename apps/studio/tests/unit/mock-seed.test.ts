// @vitest-environment node
import { readFileSync } from "node:fs";

import { describe, expect, it } from "vitest";

const read = (path: string) =>
  JSON.parse(readFileSync(new URL(path, import.meta.url), "utf8")) as unknown;

describe("mock seed", () => {
  it.each([
    ["seed/content-package.json", "seed-package.json"],
    ["examples/Publication--seed.json", "seed-publication.json"],
  ])("is an exact copy of contracts/%s (else run node scripts/gen-mock-seed.mjs)", (from, to) => {
    expect(read(`../../lib/mocks/fixtures/${to}`)).toEqual(read(`../../../../contracts/${from}`));
  });
});
