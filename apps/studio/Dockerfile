# Owner: Studio stream. Multi-stage image for Kashir Words Studio.
# Build context: apps/studio. Used by infra/deployment/docker-compose.yml.
# No settings or secrets are needed to build; the container reads them when it runs.
FROM node:24-slim AS build
WORKDIR /build
ENV NEXT_TELEMETRY_DISABLED=1 COREPACK_ENABLE_DOWNLOAD_PROMPT=0
RUN corepack enable

# Install first, so a source change does not download everything again.
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
RUN pnpm install --frozen-lockfile

COPY . .
RUN STUDIO_BUILD_STANDALONE=1 pnpm build

# ---------- Run ----------
FROM node:24-slim
WORKDIR /app
# The standalone output holds the server and only the packages it uses.
COPY --from=build /build/.next/standalone ./
COPY --from=build /build/.next/static ./.next/static
USER node

ENV NODE_ENV=production NEXT_TELEMETRY_DISABLED=1 HOSTNAME=0.0.0.0 PORT=3000
EXPOSE 3000

# The sign-in page answers 503 when the settings are wrong, and does not need the API.
HEALTHCHECK --interval=10s --timeout=5s --start-period=20s --retries=3 \
    CMD ["node", "-e", "fetch('http://127.0.0.1:' + process.env.PORT + '/login').then((r) => process.exit(r.ok ? 0 : 1), () => process.exit(1))"]

CMD ["node", "server.js"]
