# ADR-0001: Monorepo inside the existing KashirWords repository
- Status: Accepted
- Date: 2026-12-16
- Stream: Coordinator

## Context
The master plan (§3) asks for one monorepo `kashir-words/` holding iOS, backend, Studio, contracts
and docs, and requires the existing iOS project to be preserved. The existing app lives in
`github.com/majeedyaseen/KashirWords` with branches `main` (UIKit release), `REVAMPED_KASHIRWORDS`
and `V2_Attempt` (SwiftUI rework, newest).

## Decision
- Build the monorepo in the existing repository to keep history.
- Integration branch: `BUILDING_WITH_CLAUDE`, cut from `V2_Attempt` @ `e4c14ed`.
- `main`, `V2_Attempt` and `REVAMPED_KASHIRWORDS` are left untouched as snapshots.
- The iOS app is moved into `apps/ios/` by the **iOS stream as milestone M0**, using `git mv`
  of the four top-level iOS paths together so the Xcode project's relative paths stay valid.
  Phase 0 adds only new files.

## Consequences
- Repository name stays `KashirWords` (not `kashir-words`); paths inside follow the plan.
- Until iOS M0 merges, the iOS app lives at the repo root; only the iOS stream touches it.

## Alternatives considered
- New repository: cleaner but loses history and duplicates assets.
