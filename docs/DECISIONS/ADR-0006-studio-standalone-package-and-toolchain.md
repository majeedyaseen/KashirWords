# ADR-0006: Studio is a standalone pnpm package on Next.js 16 / TypeScript 5.9
- Status: Proposed
- Date: 2026-12-16
- Stream: Studio

## Context
The Studio brief (`docs/STUDIO_IMPLEMENTATION.md` §2) names Next.js (App Router), TypeScript
strict, Tailwind, pnpm, Vitest, Playwright and `openapi-typescript`, without versions or a
workspace layout. Root `package.json` / `pnpm-workspace.yaml` would be coordinator-owned files,
and the iOS and Backend streams use no JavaScript tooling.

## Decision
- `apps/studio` is a **self-contained pnpm project** (its own `package.json`, `pnpm-lock.yaml`
  and `pnpm-workspace.yaml`). There is no root JS workspace. All commands run from `apps/studio`.
- Versions at S0: Next.js 16.5 (App Router, `cacheComponents` on), React 19.3, TypeScript 5.9
  (not 7.x, which Next.js and `openapi-typescript` do not yet support), Tailwind CSS 4,
  ESLint 10 flat config + Prettier, Vitest 5 + Testing Library, Playwright 1.66, Zod 4,
  `openapi-fetch` / `openapi-typescript` 7. Node.js ≥ 24.15 (Vitest 5 / jsdom 31 requirement).
- `pnpm` is pinned through `packageManager` (`pnpm@10.34.10`).
- API types are generated into `lib/api/schema.d.ts` by `pnpm gen:api` from
  `contracts/openapi.yaml` and **committed**, so `typecheck` and `build` work without running
  the generator; `pnpm gen:api:check` fails when the committed file drifts from the contract.
- Fonts are system stacks (no `next/font/google`) so builds work offline; Kashmiri script faces
  are chosen with the word editor (S2).

## Consequences
- The Studio can be built, tested and deployed independently of the other products.
- If a root workspace is wanted later (e.g. shared scripts), it is a coordinator change.
- Contract merges require running `pnpm gen:api` and committing the result; CI should run
  `pnpm gen:api:check`.

## Alternatives considered
- Root pnpm workspace with `apps/studio` as a member: adds coordinator-owned root files for a
  single JS package.
- Generating types at build time only: hides contract drift from code review.
