import { randomBytes } from "node:crypto";

import { defineConfig, devices } from "@playwright/test";

const PORT = 3102;

/**
 * Integration tests against a REAL Kashir Words API (no mock). Opt-in, and it writes data: point
 * it at a throwaway database seeded from contracts/seed, never at one somebody uses.
 * STUDIO_IT_API_URL (including /v1) and STUDIO_IT_PASSWORD are required; see README.
 */
const apiUrl = process.env.STUDIO_IT_API_URL;
if (!apiUrl || !process.env.STUDIO_IT_PASSWORD)
  throw new Error("Set STUDIO_IT_API_URL and STUDIO_IT_PASSWORD (see apps/studio/README.md).");

export default defineConfig({
  testDir: "tests/e2e-backend",
  outputDir: "test-results/backend",
  workers: 1,
  timeout: 60_000,
  expect: { timeout: 10_000 },
  reporter: [["list"]],
  use: {
    ...devices["Desktop Chrome"],
    baseURL: `http://localhost:${PORT}`,
    trace: "retain-on-failure",
    actionTimeout: 30_000,
  },
  webServer: {
    command: `pnpm exec next start --port ${PORT}`,
    url: `http://localhost:${PORT}/login`,
    reuseExistingServer: false,
    timeout: 60_000,
    env: {
      STUDIO_API_BASE_URL: apiUrl,
      STUDIO_API_MODE: "live",
      STUDIO_SESSION_SECRET: randomBytes(32).toString("base64"),
    },
  },
});
