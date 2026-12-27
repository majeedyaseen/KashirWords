# Kashir Words Studio

Internal content-management web app for Kashir Words editors, reviewers and publishers.
Source of truth: [`docs/MASTER_BUILD_PLAN.md`](../../docs/MASTER_BUILD_PLAN.md) §6; brief:
[`docs/STUDIO_IMPLEMENTATION.md`](../../docs/STUDIO_IMPLEMENTATION.md); toolchain:
[ADR-0006](../../docs/DECISIONS/ADR-0006-studio-standalone-package-and-toolchain.md); sessions and
mock mode: [ADR-0007](../../docs/DECISIONS/ADR-0007-studio-session-and-mock-mode.md); components:
[docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md).

**Status: milestone S5 (publishing), on contract 1.0.0-rc.3.** Sign-in with httpOnly sessions and refresh
rotation, role-aware navigation, the dashboard (real counts), the words list (search, filters,
pagination), the word editor (written forms per script, verification, translations, categories,
notes, duplicate warnings, live preview, revision conflicts) and category management (create,
edit, reorder, archive), and assets: MP3 and image uploads with browser-side type/size/dimension
checks and SHA-256, direct-to-storage upload with progress, server verification, playback and
image preview, primary image, replace-as-new-version, alt text, and an asset library
([ADR-0016](../../docs/DECISIONS/ADR-0016-studio-asset-upload-pipeline.md)). Lessons
have a list and a builder (ordered words, exercise sequence, reward selection, quality warnings,
preview), and learning paths have an editor for units, lesson order and map location keys.
Publishing has a draft check with links to
each problem, a publish confirmation with notes, version history and rollback, and there is an audit
log. All of this is tested against the real API with object storage (Backend B0–B4 as merged, see
[Backend integration tests](#backend-integration-tests)). Not yet implemented: category
illustrations and type-specific exercise settings. Editor workflow:
[docs/CONTENT_WORKFLOW.md](../../docs/CONTENT_WORKFLOW.md).

## Requirements

- Node.js ≥ 24.15
- pnpm 10 (`npm install -g pnpm@10`, or run every command as `npx pnpm@10 …`)

## Setup

```bash
cd apps/studio
pnpm install
cp .env.example .env.local   # then edit; .env.local is git-ignored
pnpm dev                     # http://localhost:3000
```

### Environment

Read only on the server (`lib/env.ts`), validated with Zod at request time. `next build` needs no
values.

| Variable                | Required      | Purpose                                                   |
| ----------------------- | ------------- | --------------------------------------------------------- |
| `STUDIO_API_BASE_URL`   | yes (runtime) | API root including `/v1`, e.g. `http://localhost:8080/v1` |
| `STUDIO_SESSION_SECRET` | from S1       | ≥ 32 chars; signs the session cookie. Never commit it     |

An invalid configuration is reported with every problem listed.

| Optional variable                | Default | Purpose                                             |
| -------------------------------- | ------- | --------------------------------------------------- |
| `STUDIO_API_MODE`                | `live`  | `mock` answers API calls in-process (see Mock mode) |
| `STUDIO_MOCK_ACCESS_TTL_SECONDS` | `900`   | Mock access-token lifetime                          |

### Container image

`docker build -t kashir-words-studio apps/studio` (from the repository root) builds the image that the
reference deployment runs, on port 3000. It takes the same variables when it starts and needs none to
build. Hosting: [docs/DEPLOYMENT.md](../../docs/DEPLOYMENT.md),
[ADR-0023](../../docs/DECISIONS/ADR-0023-studio-hosting.md).

### Mock mode

`STUDIO_API_MODE=mock` answers `/auth/*`, `/admin/dashboard`, `/admin/words*`,
`/admin/categories*`, `/admin/assets*`, `/admin/lessons*`, `/admin/learning-paths*`, `/admin/content/*`, `/admin/audit-log` and
`/config/rewards` in-process from `lib/mocks/`, with a "MOCK DATA" banner on every page. Every other
endpoint answers `501`. It is not a backend integration.

- Fake accounts (password `mock-password`): `superadmin@`, `editor@`,
  `publisher@mock.kashirwords.test`.
- Data starts as if the canonical seed (`contracts/seed`: 61 words, 12 lessons, 1 path) had just
  been published as version 1. It lives in memory and resets on restart. After the seed changes, run
  `node scripts/gen-mock-seed.mjs`; a unit test fails while the copy differs.
- Uploads go to `app/api/mock-storage/[id]`, an in-memory stand-in for presigned URLs (404 in live
  mode). Legacy recordings have metadata but no playback.

### Backend integration tests

`pnpm test:e2e:backend` drives the Studio UI against a real API, without the mock. It **writes
data** and expects a freshly seeded database, so never point it at one somebody uses:

1. Start an API with a new, migrated and seeded database (see `infra/local-development/`).
   `App seed` needs `--recordings` and `--publish`, and the storage bucket must allow `PUT` from
   `http://localhost:3102`.
2. Create `publisher@` and `contentEditor@studio-it.test` with `App create-admin`,
   all with one throwaway password.
3. `pnpm build`, then run it with `STUDIO_IT_API_URL` (including `/v1`) and `STUDIO_IT_PASSWORD` set.

## Scripts

| Command                             | What it does                                                                                                                                                    |
| ----------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `pnpm dev`                          | Dev server on port 3000                                                                                                                                         |
| `pnpm build` / `pnpm start`         | Production build / serve on port 3000                                                                                                                           |
| `pnpm lint`                         | ESLint (Next.js core-web-vitals + TypeScript + Prettier compat), zero warnings                                                                                  |
| `pnpm typecheck`                    | `next typegen` + `tsc --noEmit` (strict)                                                                                                                        |
| `pnpm test`                         | Vitest unit/component tests (`tests/unit`)                                                                                                                      |
| `pnpm test:e2e`                     | Playwright against the production build on ports 3100, 3101 and 3103 (run `pnpm build` first; first time: `pnpm exec playwright install --only-shell chromium`) |
| `pnpm test:e2e:backend`             | Playwright against a real API on a throwaway database (see above)                                                                                               |
| `pnpm format` / `pnpm format:check` | Prettier (with Tailwind class sorting)                                                                                                                          |
| `pnpm gen:api`                      | Regenerate `lib/api/schema.d.ts` from `contracts/openapi.yaml`                                                                                                  |
| `pnpm gen:api:check`                | Fail if the committed API types differ from the contract                                                                                                        |

Run `pnpm gen:api` after every contract merge and commit the result. A resulting type error is a
contract signal — fix the code, never silence it with `any`.

## Structure

```text
app/                      routes (App Router)
  (auth)/login/           sign-in page
  (studio)/layout.tsx     authenticated shell (session check, toasts)
  (studio)/dashboard/     dashboard
proxy.ts                  auth gate + refresh-token rotation
components/ui/            design-system primitives (see docs/DESIGN_SYSTEM.md)
components/shell/         app shell, role-aware nav, user menu, mock banner, config status
features/auth/            login form, schema, Server Actions
features/words/           words list, query helpers, editor form, preview, Server Actions
features/categories/      categories table, form dialog, row actions, Server Actions
features/dashboard/       dashboard figures
features/lessons/         lessons list, builder, word picker, schema and warnings, preview
features/learning-paths/  path editor, model (validation, warnings), Server Action
features/publishing/      draft check, publish and rollback dialogs, version history, Server Actions
features/audit/           audit log table and filters
features/assets/          upload hook/button, audio and image panels, asset library, Server Actions
lib/assets/               upload policy, byte-level type/dimension/duration parsing, SHA-256, XHR PUT
features/navigation/      navigation model (milestone + roles per section)
lib/auth/                 session sealing, auth flows, refresh coordinator, DAL, roles
lib/api/                  generated OpenAPI types, typed client, error mapping
tests/e2e-backend/        Playwright against a real API (opt-in)
lib/mocks/                MOCK ONLY: in-process auth + admin API for STUDIO_API_MODE=mock
scripts/                  mock fixture generator
lib/env*.ts               server environment schema and accessors
tests/unit, tests/e2e     Vitest (+ axe-core) and Playwright (+ @axe-core/playwright)
docs/                     design system, milestone screenshots
```

## Rules

- Never invent Kashmiri words, translations, transliterations, script forms or pronunciations.
- Tokens live only in httpOnly cookies handled by the Next.js server layer.
- Mock mode is opt-in and always shows a "MOCK DATA" banner.
- Every visible control calls the real backend or is disabled and marked "Not yet implemented".
