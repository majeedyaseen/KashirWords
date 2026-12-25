/**
 * Copies the canonical seed (contracts/seed, contracts/examples) into the mock's fixtures, so the
 * Studio build never imports files from outside apps/studio. Never edit the copies: a unit test
 * fails when they differ from the contract. Usage: node scripts/gen-mock-seed.mjs
 */
import { readFileSync, writeFileSync } from "node:fs";

const contracts = new URL("../../../contracts/", import.meta.url);
const fixtures = new URL("../lib/mocks/fixtures/", import.meta.url);

for (const [from, to] of [
  ["seed/content-package.json", "seed-package.json"],
  ["examples/Publication--seed.json", "seed-publication.json"],
]) {
  const data = JSON.parse(readFileSync(new URL(from, contracts), "utf8"));
  writeFileSync(new URL(to, fixtures), `${JSON.stringify(data, null, 2)}\n`);
  console.log(`${from} → lib/mocks/fixtures/${to}`);
}
