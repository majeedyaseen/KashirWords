# Kashir Words Studio

Internal content-management web app for Kashir Words editors, reviewers and publishers.
Source of truth: [`docs/MASTER_BUILD_PLAN.md`](../../docs/MASTER_BUILD_PLAN.md) §6; brief:
[`docs/STUDIO_IMPLEMENTATION.md`](../../docs/STUDIO_IMPLEMENTATION.md); toolchain:
[ADR-0006](../../docs/DECISIONS/ADR-0006-studio-standalone-package-and-toolchain.md); sessions and
mock mode: [ADR-0007](../../docs/DECISIONS/ADR-0007-studio-session-and-mock-mode.md); components:
[docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md).

**Status: milestone S1 (design system + auth).** Sign-in, sign-out, refresh-token rotation and
role-aware navigation work against the API's `/auth/*` endpoints, or against the opt-in mock.
No content sections exist yet; they are shown disabled and labelled "Not yet implemented".
The real backend does not implement `/auth/*` yet, so live sign-in has not been tested end to end.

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
features/navigation/      navigation model (milestone + roles per section)
lib/auth/                 session sealing, auth flows, refresh coordinator, DAL, roles
lib/api/                  generated OpenAPI types, typed client, error mapping
lib/mocks/                MOCK ONLY: in-process auth API for STUDIO_API_MODE=mock
lib/env*.ts               server environment schema and accessors
tests/unit, tests/e2e     Vitest (+ axe-core) and Playwright (+ @axe-core/playwright)
docs/                     design system, milestone screenshots
```

## Rules

- Never invent Kashmiri words, translations, transliterations, script forms or pronunciations.
- Tokens live only in httpOnly cookies handled by the Next.js server layer.
- Mock mode is opt-in and always shows a "MOCK DATA" banner.
- Every visible control calls the real backend or is disabled and marked "Not yet implemented".
