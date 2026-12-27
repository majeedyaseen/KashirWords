import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  // Only for the container image (Dockerfile): `next start` does not support this output.
  output: process.env.STUDIO_BUILD_STANDALONE ? "standalone" : undefined,
  cacheComponents: true,
  partialPrefetching: true,
  poweredByHeader: false,
  reactStrictMode: true,
  turbopack: {
    rules: {
      "*.css": {
        loaders: ["@tailwindcss/turbopack"],
        as: "*.css",
      },
    },
  },
};

export default nextConfig;
