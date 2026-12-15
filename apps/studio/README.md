# Kashir Words Studio

Internal content-management web app for Kashir Words editors, reviewers and publishers.
Source of truth: [`docs/MASTER_BUILD_PLAN.md`](../../docs/MASTER_BUILD_PLAN.md) §6; brief:
[`docs/STUDIO_IMPLEMENTATION.md`](../../docs/STUDIO_IMPLEMENTATION.md); toolchain:
[ADR-0006](../../docs/DECISIONS/ADR-0006-studio-standalone-package-and-toolchain.md).

**Status: milestone S0 (skeleton).** The app shell and tooling exist. The Studio does not talk to
the API yet: there is no sign-in, no data and no mock mode. Sections that are not built are shown
disabled and labelled "Not yet implemented".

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
  (studio)/layout.tsx     authenticated shell (auth guard arrives in S1)
  (studio)/dashboard/     dashboard (empty state until S2)
components/shell/         app shell, side navigation, API configuration status
features/navigation/      navigation model (which sections exist, which milestone ships them)
lib/env*.ts               server environment schema and accessor
lib/api/                  generated OpenAPI types + typed client (server-side only)
tests/unit, tests/e2e     Vitest and Playwright
docs/screenshots/         milestone verification screenshots
```

## Rules

- Never invent Kashmiri words, translations, transliterations, script forms or pronunciations.
- Tokens live only in httpOnly cookies handled by the Next.js server layer (from S1).
- Mock mode (S1) is opt-in, uses `contracts/examples/`, and shows a "MOCK DATA" banner.
- Every visible control calls the real backend or is disabled and marked "Not yet implemented".
