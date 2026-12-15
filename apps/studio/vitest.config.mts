import react from "@vitejs/plugin-react";
import { defineConfig } from "vitest/config";

export default defineConfig({
  plugins: [react()],
  test: {
    environment: "jsdom",
    include: ["tests/unit/**/*.test.{ts,tsx}"],
    setupFiles: ["tests/unit/setup.ts"],
    restoreMocks: true,
  },
  resolve: {
    tsconfigPaths: true,
    alias: {
      // `server-only` throws when imported outside a React Server environment; unit tests
      // exercise server modules directly, so replace it with an empty module there.
      "server-only": new URL("./tests/unit/server-only-stub.ts", import.meta.url).pathname,
    },
  },
});
