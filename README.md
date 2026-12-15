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

_To be written by the Backend stream (M0)._

## Studio

_To be written by the Studio stream (M0)._
