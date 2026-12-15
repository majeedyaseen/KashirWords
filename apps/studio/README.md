# Kashir Words Studio

Internal content-management web app for Kashir Words editors, reviewers and publishers.
Source of truth: [`docs/MASTER_BUILD_PLAN.md`](../../docs/MASTER_BUILD_PLAN.md) §6; brief:
[`docs/STUDIO_IMPLEMENTATION.md`](../../docs/STUDIO_IMPLEMENTATION.md); toolchain:
[ADR-0006](../../docs/DECISIONS/ADR-0006-studio-standalone-package-and-toolchain.md); sessions and
mock mode: [ADR-0007](../../docs/DECISIONS/ADR-0007-studio-session-and-mock-mode.md); components:
[docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md).

**Status: milestone S3 (assets).** Sign-in with httpOnly sessions and refresh
rotation, role-aware navigation, the dashboard (real counts), the words list (search, filters,
pagination), the word editor (written forms per script, verification, translations, categories,
notes, duplicate warnings, live preview, revision conflicts) and category management (create,
edit, reorder, archive), and assets: MP3 and image uploads with browser-side type/size/dimension
checks and SHA-256, direct-to-storage upload with progress, server verification, playback and
image preview, primary image, replace-as-new-version, and an asset library
([ADR-0010](../../docs/DECISIONS/ADR-0010-studio-asset-upload-pipeline.md)). Lessons, learning
paths, publishing and alt-text editing are shown disabled and labelled "Not yet implemented". The
real backend does not implement `/auth/*` or `/admin/*` yet,
so everything has been exercised only against the opt-in mock. Editor workflow:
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

An invalid configuration is reported in the sidebar footer with every problem listed.

## Scripts

| Command                             | What it does                                                                                                                                    |
| ----------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| `pnpm dev`                          | Dev server on port 3000                                                                                                                         |
| `pnpm build` / `pnpm start`         | Production build / serve on port 3000                                                                                                           |
| `pnpm lint`                         | ESLint (Next.js core-web-vitals + TypeScript + Prettier compat), zero warnings                                                                  |
| `pnpm typecheck`                    | `next typegen` + `tsc --noEmit` (strict)                                                                                                        |
| `pnpm test`                         | Vitest unit/component tests (`tests/unit`)                                                                                                      |
| `pnpm test:e2e`                     | Playwright against the production build on port 3100 (run `pnpm build` first; first time: `pnpm exec playwright install --only-shell chromium`) |
| `pnpm format` / `pnpm format:check` | Prettier (with Tailwind class sorting)                                                                                                          |
| `pnpm gen:api`                      | Regenerate `lib/api/schema.d.ts` from `contracts/openapi.yaml`                                                                                  |
| `pnpm gen:api:check`                | Fail if the committed API types differ from the contract                                                                                        |

Run `pnpm gen:api` after every contract merge and commit the result. A resulting type error is a
contract signal — fix the code, never silence it with `any`.

## Structure

```text
app/                      routes (App Router)
  (auth)/login/           sign-in page
  (studio)/layout.tsx     authenticated shell (session check, toasts)
  (studio)/dashboard/     dashboard (empty state until S2)
proxy.ts                  auth gate + refresh-token rotation
components/ui/            design-system primitives (see docs/DESIGN_SYSTEM.md)
components/shell/         app shell, role-aware nav, user menu, mock banner, config status
features/auth/            login form, schema, Server Actions
features/words/           words list, query helpers, editor form, preview, Server Actions
features/categories/      categories table, form dialog, row actions, Server Actions
features/dashboard/       dashboard figures
features/assets/          upload hook/button, audio and image panels, asset library, Server Actions
lib/assets/               upload policy, byte-level type/dimension/duration parsing, SHA-256, XHR PUT
features/navigation/      navigation model (milestone + roles per section)
lib/auth/                 session sealing, auth flows, refresh coordinator, DAL, roles
lib/api/                  generated OpenAPI types, typed client, error mapping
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
