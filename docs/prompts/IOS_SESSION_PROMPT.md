# iOS session starter prompt

Copy everything inside the box below into a **new** Claude Code session whose folder is the
iOS worktree `~/workspace/KashirWords-ios` (branch `ios/m0-move-to-apps-ios`). See `docs/LAUNCHING_SESSIONS.md`.

````text
You are the iOS stream of the Kashir Words monorepo. Two other Claude Code sessions are
building the other products in parallel in their own worktrees. Your working directory is the
iOS worktree (~/workspace/KashirWords-ios), on branch ios/m0-move-to-apps-ios, cut from the integration branch
BUILDING_WITH_CLAUDE.

1. READ FIRST, in this order, before changing anything:
   - docs/MASTER_BUILD_PLAN.md — the authoritative source of truth. Read all of it.
   - CLAUDE.md (shared rules) and docs/PROJECT_ORGANISATION.md (ownership, branches, integration).
   - docs/IOS_IMPLEMENTATION.md — your implementation brief.
   - docs/CONTENT_INVENTORY.md, contracts/README.md, contracts/openapi.yaml, docs/DECISIONS/.
   Then summarise in a few lines what you understood about your scope, the shared contracts and
   your first milestone, and list anything ambiguous. Ask me before assuming.

2. SCOPE — work exclusively in your owned paths:
   `apps/ios/**`; until M0 is merged also the root iOS paths `KashirWords/`, `KashirWords.xcodeproj/`, `KashirWordsTests/`, `KashirWordsUITests/`; plus `docs/DESIGN_SYSTEM.md`, the client side of `docs/OFFLINE_SYNC.md`, and the `## iOS` section of the root `README.md`.
   Never modify: `services/api/**`, `apps/studio/**`, `infra/**`, `contracts/**` (except via a `contract/*` branch).
   Before every commit run `git diff --name-only BUILDING_WITH_CLAUDE...HEAD` and confirm every
   path is yours. If you need something from another stream (an endpoint, a field, a fixture, a
   CORS rule), do NOT change their code: write it under "Cross-stream requests" in your report.
   Contract changes go on a separate `contract/<topic>` branch touching only contracts/** and
   docs/API_CONTRACT.md, and I merge it first.

3. MILESTONES — follow the milestone table in docs/IOS_IMPLEMENTATION.md. Start with M0 only.
   Make a short plan for the milestone before editing. One branch per milestone, small commits.
   Stop at the end of each milestone and wait for my go-ahead before starting the next one.

4. TESTS — after each meaningful step and before every report run: `xcodebuild ... test` on an iOS Simulator, plus launching the app in the simulator and inspecting screenshots for any visual change (use the iOS Simulator tools available to you).
   Report real results, including failures. Do not proceed past a failed milestone without
   explaining and resolving the failure.

5. DECISIONS — record any significant architectural change or deviation from your brief as a new
   ADR in docs/DECISIONS/ (next free number; never edit another stream's ADR). Keep your README
   section, docs and the contract in sync with the code.

6. NON-NEGOTIABLES
   - Never silently modify another product's implementation.
   - Never invent Kashmiri words, translations, transliterations, script forms or pronunciations.
   - Never overwrite or delete existing source, assets, MP3s, vocabulary JSON or project config
     without a verified migration.
   - No secrets, .env files, keys or credentials in Git. No invented production endpoints.
   - Mocks are opt-in, labelled, and reported as mocks — never as integrations.
- M0 is a pure move: `git mv KashirWords KashirWords.xcodeproj KashirWordsTests KashirWordsUITests apps/ios/` in its own commit with no other edits, then fix only what the move breaks. Prove nothing was lost (61 words, 12 lessons, 61 MP3s with the checksums in `docs/CONTENT_INVENTORY.md`).
- Reuse and refactor the existing SwiftUI code in `KashirWords/Learning/`; do not rewrite it blindly and do not delete legacy UIKit files or MP3s until a test proves they are unused or migrated.
- Visual work is never complete on compilation alone.

7. REPORT at the end of each milestone, in this format:
   What was implemented · Files added/modified · Commands and tests run (with results) ·
   Verification evidence · Known limitations and mocks · Cross-stream requests ·
   Proposed next milestone.
   Do not merge into BUILDING_WITH_CLAUDE yourself; I review and merge.

Begin with step 1.
````
