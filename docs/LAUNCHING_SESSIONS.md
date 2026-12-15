# Launching the three parallel sessions

> Authoritative source of truth: [`MASTER_BUILD_PLAN.md`](MASTER_BUILD_PLAN.md).
> Organisation and rules: [`PROJECT_ORGANISATION.md`](PROJECT_ORGANISATION.md).

Nothing here is automatic. You create the worktrees and start each session yourself.

## 0. Prerequisites (once)

- Phase 0 files are **committed** on `BUILDING_WITH_CLAUDE` (worktrees only see committed files).
- Optional but recommended: push the branch so PRs can target it:
  `git push -u origin BUILDING_WITH_CLAUDE`
- Tooling: Xcode 16+ with an iOS 17+ simulator (iOS); Swift 6 toolchain + Docker Desktop (Backend);
  Node 20+ and pnpm (Studio).

## 1. Create one worktree per stream

Run from `~/workspace/KashirWords`:

```bash
git worktree add ../KashirWords-backend -b backend/m0-vapor-skeleton BUILDING_WITH_CLAUDE
git worktree add ../KashirWords-ios     -b ios/m0-move-to-apps-ios   BUILDING_WITH_CLAUDE
git worktree add ../KashirWords-studio  -b studio/m0-next-skeleton   BUILDING_WITH_CLAUDE
git worktree list
```

## 2. Start each session in its own folder

| Session | Folder to open | Prompt to paste |
|---|---|---|
| Backend | `~/workspace/KashirWords-backend` | `docs/prompts/BACKEND_SESSION_PROMPT.md` |
| iOS | `~/workspace/KashirWords-ios` | `docs/prompts/IOS_SESSION_PROMPT.md` |
| Studio | `~/workspace/KashirWords-studio` | `docs/prompts/STUDIO_SESSION_PROMPT.md` |

In the Claude desktop app: start a new Code session, choose the worktree folder above as the
project folder (not `~/workspace/KashirWords`), and paste the text inside the prompt's box.
From a terminal instead: `cd ~/workspace/KashirWords-backend && claude`, then paste.

Recommended start order: Backend first (it owns the contract and Docker stack), then iOS and
Studio — all three can run at the same time because their owned paths do not overlap.

## 3. Your loop as coordinator

1. Each session stops after a milestone and reports.
2. Review the report and diff (`git diff BUILDING_WITH_CLAUDE...<branch> --stat`), confirm only
   owned paths changed.
3. Merge into the integration branch (or via a GitHub PR with base `BUILDING_WITH_CLAUDE`):
   merge `contract/*` branches first, then stream branches.
4. Tell the other sessions to bring in the integration branch: "Merge BUILDING_WITH_CLAUDE into
   your branch and regenerate anything derived from contracts/."
5. Relay any "Cross-stream requests" to the owning session.
6. Give the go-ahead for the next milestone; the session creates the next `<stream>/<slug>` branch
   in the same worktree from the updated integration branch.

## 4. Integration checkpoints

| Checkpoint | Sessions involved | What to ask for |
|---|---|---|
| I-1 Contract v1.0 freeze | Backend (B2) → all | Backend merges `contract/v1-core`; iOS and Studio regenerate / re-test against it |
| I-2 Studio ↔ Backend | Studio S3 + Backend B3 | Editor logs in, creates a word, uploads MP3, publishes, against the local stack |
| I-3 iOS ↔ Backend content | iOS M2 + Backend B3 | Simulator app fetches the manifest and activates the package |
| I-4 Progress sync | iOS M6 + Backend B4 | Retried events never double XP |
| I-5 End-to-end | all | The 10-step journey in master plan §10 |

## 5. Cleanup

After a stream is finished and merged: `git worktree remove ../KashirWords-<stream>`.
