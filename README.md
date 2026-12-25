# Kashir Words

A platform for learning Kashmiri, made of three independent products in one monorepo:

| Product | Path | Stack | Status |
|---|---|---|---|
| iOS learning game | `apps/ios/` (today still at the repo root: `KashirWords/`, `KashirWords.xcodeproj`) | Swift 6, SwiftUI | Existing SwiftUI app; moved in iOS M0 |
| Backend API | `services/api/` | Swift, Vapor, PostgreSQL, S3-compatible storage | Not started |
| Studio (admin CMS) | `apps/studio/` | Next.js, TypeScript, Tailwind | Not started |

Start here:

- [`docs/MASTER_BUILD_PLAN.md`](docs/MASTER_BUILD_PLAN.md) — source of truth.
- [`docs/PROJECT_ORGANISATION.md`](docs/PROJECT_ORGANISATION.md) — ownership, branches, worktrees.
- [`docs/CONTENT_INVENTORY.md`](docs/CONTENT_INVENTORY.md) — the 61 words, 61 MP3s, 12 lessons.
- [`contracts/`](contracts/README.md) — the shared API contract.
- Implementation briefs: [iOS](docs/IOS_IMPLEMENTATION.md) · [Backend](docs/BACKEND_IMPLEMENTATION.md) · [Studio](docs/STUDIO_IMPLEMENTATION.md).
- Session prompts: [`docs/prompts/`](docs/prompts/) · launch steps: [`docs/LAUNCHING_SESSIONS.md`](docs/LAUNCHING_SESSIONS.md).

## Running locally

Each stream adds its own section below as it lands. Default ports: API 8080, Studio 3000,
Postgres 5432, MinIO 9000/9001.

## iOS

The app lives in [`apps/ios/`](apps/ios/README.md) (moved there in iOS M0 with history kept).
It runs fully offline from bundled content; no backend or secrets are needed.

```bash
xcodebuild -project apps/ios/KashirWords.xcodeproj -scheme KashirWords \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

Or open `apps/ios/KashirWords.xcodeproj` in Xcode and run the `KashirWords` scheme.
See [`apps/ios/README.md`](apps/ios/README.md) for layout and tests.

## Backend

Swift 6 + Vapor 4 API in [`services/api/`](services/api/README.md). Status: B5 (admin sign-in, roles,
content editing, uploads, publishing, public content, learner progress sync, deployment setup; no environment exists yet,
see [`docs/DEPLOYMENT.md`](docs/DEPLOYMENT.md)). The Backend stream owns the local Docker stack (PostgreSQL 16 + RustFS S3-compatible storage + API; see ADR-0008):

```bash
docker compose -f infra/local-development/docker-compose.yml up -d --build   # start
curl -i http://localhost:8080/v1/health/ready                                 # expect 200
docker compose -f infra/local-development/docker-compose.yml down             # stop
```

Native run and tests: `cd services/api && swift run App serve` / `scripts/ci.sh`. Details,
variables and ports: [`services/api/README.md`](services/api/README.md). The stack starts with
the 61 legacy words and recordings published as version 1, and no account; create one (you choose the password at a hidden prompt):

```bash
docker compose -f infra/local-development/docker-compose.yml exec api ./App create-admin --email you@example.com --name "Your name" --env development
```

## Studio

Next.js admin app in [`apps/studio/`](apps/studio/README.md) — a standalone pnpm project
([ADR-0006](docs/DECISIONS/ADR-0006-studio-standalone-package-and-toolchain.md)).
Status: S5 — sign-in ([ADR-0007](docs/DECISIONS/ADR-0007-studio-session-and-mock-mode.md)),
dashboard, words, categories, lessons, learning paths, publishing, version history, audit log
([editor workflow](docs/CONTENT_WORKFLOW.md)) and audio/image uploads
([ADR-0016](docs/DECISIONS/ADR-0016-studio-asset-upload-pipeline.md)). Works with the local
API (`STUDIO_API_BASE_URL=http://localhost:8080/v1`); contract 1.0.0-rc.3. Without a backend, use the opt-in mock: `STUDIO_API_MODE=mock` (shows a
"MOCK DATA" banner). Requires Node.js ≥ 24.15 and pnpm 10.

```bash
cd apps/studio
pnpm install
cp .env.example .env.local   # set STUDIO_SESSION_SECRET (openssl rand -base64 32)
pnpm dev                     # http://localhost:3000
```

Checks: `pnpm lint && pnpm typecheck && pnpm test && pnpm build && pnpm test:e2e`.
Regenerate API types after a contract change: `pnpm gen:api`.
