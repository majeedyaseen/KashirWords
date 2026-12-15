# Kashir Words — rules for every Claude Code session

This monorepo holds three independent products. Read before doing anything:

1. `docs/MASTER_BUILD_PLAN.md` — authoritative source of truth.
2. `docs/PROJECT_ORGANISATION.md` — structure, ownership, branches, worktrees, integration.
3. Your stream's brief: `docs/IOS_IMPLEMENTATION.md`, `docs/BACKEND_IMPLEMENTATION.md` or
   `docs/STUDIO_IMPLEMENTATION.md`.
4. `contracts/README.md` and `docs/DECISIONS/`.

## Hard rules

- **Stay in your stream's owned paths** (table in `docs/PROJECT_ORGANISATION.md` §3). Never
  modify another stream's code. Need something from another stream? Write it under
  "Cross-stream requests" in your milestone report.
- **Contracts change only through a `contract/<topic>` branch** that touches `contracts/**` and
  `docs/API_CONTRACT.md` only.
- **Never invent Kashmiri content**: no new words, translations, transliterations, script forms or
  pronunciations. Content comes from the 61 legacy entries (`docs/CONTENT_INVENTORY.md`) or from
  a human editor.
- **Never delete or overwrite** existing source, assets, MP3s, vocabulary JSON or project
  configuration without a verified migration.
- No secrets, `.env` files, signing keys or credentials in Git.
- No fake integrations: mocks live in `*Mock*`/`mocks/` paths, are opt-in, and are reported as mocks.
- Work milestone by milestone on a `<stream>/<milestone-slug>` branch in your own worktree.
  Build and test before reporting. Do not start the next milestone without the user's go-ahead.
- Record significant architectural decisions as a new ADR in `docs/DECISIONS/`.

## Milestone report format

What was implemented · Files added/modified · Commands and tests run (with results) ·
Verification evidence (screenshots for iOS UI) · Known limitations and mocks ·
Cross-stream requests · Proposed next milestone.
