import { randomBytes } from "node:crypto";

import { defineConfig, devices } from "@playwright/test";

const MOCK_PORT = 3100;
const LIVE_PORT = 3101;
const PUBLISHING_PORT = 3103;
/** Mock access tokens live this long, so the suite also exercises refresh-token rotation. */
export const MOCK_ACCESS_TTL_SECONDS = 35;

const secret = () => randomBytes(32).toString("base64");

/**
 * Both servers run the production build (`pnpm build` first).
 * - `mock`: STUDIO_API_MODE=mock — exercises the Studio's own auth layer against lib/mocks.
 *   These are mock-mode tests, not backend integration tests.
 * - `mock-publishing`: the same, with a store of its own, because publishing touches every item.
 * - `live-api-down`: live mode pointed at a port where nothing listens, to prove the Studio
 *   reports an unreachable API honestly.
 */
export default defineConfig({
  testDir: "tests/e2e",
  outputDir: "test-results",
  fullyParallel: true,
  forbidOnly: !!process.env.CI,
  retries: process.env.CI ? 1 : 0,
  reporter: [["list"], ["html", { open: "never" }]],
  use: { trace: "retain-on-failure" },
  projects: [
    {
      name: "mock",
      testIgnore: /(live|publishing)\//,
      use: { ...devices["Desktop Chrome"], baseURL: `http://localhost:${MOCK_PORT}` },
    },
    {
      name: "mock-publishing",
      testMatch: /publishing\/.*\.spec\.ts/,
      use: { ...devices["Desktop Chrome"], baseURL: `http://localhost:${PUBLISHING_PORT}` },
    },
    {
      name: "live-api-down",
      testMatch: /live\/.*\.spec\.ts/,
      use: { ...devices["Desktop Chrome"], baseURL: `http://localhost:${LIVE_PORT}` },
    },
  ],
  webServer: [
    ...[MOCK_PORT, PUBLISHING_PORT].map((port) => ({
      command: `pnpm exec next start --port ${port}`,
      url: `http://localhost:${port}/login`,
      // Never reuse: each server must run with exactly this environment.
      reuseExistingServer: false,
      timeout: 60_000,
      env: {
        STUDIO_API_BASE_URL: "http://localhost:8080/v1",
        STUDIO_API_MODE: "mock",
        STUDIO_SESSION_SECRET: secret(),
        STUDIO_MOCK_ACCESS_TTL_SECONDS: String(MOCK_ACCESS_TTL_SECONDS),
      },
    })),
    {
      command: `pnpm exec next start --port ${LIVE_PORT}`,
      url: `http://localhost:${LIVE_PORT}/login`,
      reuseExistingServer: false,
      timeout: 60_000,
      env: {
        STUDIO_API_BASE_URL: "http://127.0.0.1:9/v1",
        STUDIO_API_MODE: "live",
        STUDIO_SESSION_SECRET: secret(),
      },
    },
  ],
});
