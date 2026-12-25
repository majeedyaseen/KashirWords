# ADR-0010: iOS local storage — content packages as files, progress in SwiftData
- Status: Proposed (first committed as ADR-0009 on `ios/m1-architecture-foundation`; renumbered because Backend's ADR-0009 took that number)
- Date: 2026-12-16
- Stream: iOS

## Context
iOS M1 needs contract-shaped content models (UUIDs, `writtenForms`, `legacyKey`) and durable
learner progress, while the canonical seed package (`contracts/seed/`, Backend M2) and the
contract examples (`contracts/examples/`) do not exist yet. Installed V2 builds keep progress
in `Application Support/KashirWords/learner-profile.json`, keyed by legacy slugs. Progress must
survive the upgrade, and the existing screens must keep working on the 61 legacy words.

## Decision
- **Content is immutable, whole-package data**, not a database. `ContentRepository` returns one
  validated `LearningContent` snapshot. `BundledContentRepository` prefers a bundled contract
  package (`SeedContent/package.json`, decoded by `Contract.ContentPackage` and checked by
  `ContentPackageMapper`) and otherwise reads the legacy JSON through `LegacyContentSource`.
  A package that fails validation is rejected whole; unsupported optional items are skipped and
  reported as `ContentIssue`s. Downloaded packages (ADR-0011) sit behind the same protocol.
- **Until `contracts/seed/` exists, `LegacyContentSource` computes ADR-0003 IDs** from the legacy
  slugs (UUIDv5 over `"<kind>:<legacy-id>"`) and maps each romanisation to one `Latn` written
  form with `verificationStatus: legacy`. It adds no Kashmiri content. When the Backend seed lands,
  iOS bundles it and the IDs must match; `ContentContractTests` pins reference values for that.
- **Progress lives in SwiftData** (`ProgressSchemaV1`: learner, word progress and lesson progress
  records, keyed by content UUIDs) at `Application Support/KashirWords/Progress.store`, behind
  `ProgressRepository`. Schema changes go through `ProgressMigrationPlan`. Scoring rules are pure
  functions (`ProgressRules`) with no storage.
- **V2 import is once and non-destructive.** On a store's first open, `learner-profile.json` is
  decoded, legacy slug keys become ADR-0003 IDs, and the result is written to SwiftData with
  `importedLegacyProfileAt`. The JSON file is never modified or deleted. An unreadable file is
  reported (`legacyImport == .skippedUnreadable`) and the learner starts fresh.
- **Dependencies come from `AppContainer`** (content, progress, entitlements, asset lookup,
  configuration). Build settings come from `Config/*.xcconfig` via Info.plist (`KWAPIBaseURL`):
  Debug points at the local dev API, Release is empty (no remote content) until a real
  endpoint is agreed.
- The legacy UIKit sources and storyboards stay in `apps/ios/KashirWords/Legacy/` for reference
  but are not compiled or bundled (`LegacyCodeTests` checks this).

## Consequences
- Screens and engines use UUIDs only; legacy slugs survive as `legacyKey`, the illustration key
  and the composer's stable seed, so exercises and ordering are unchanged for legacy lessons.
- Rolling back to a V2 build still works: it reads its untouched JSON (without later progress).
- Sync (M4+) can read progress records directly by content UUID.
- Two content sources exist until the seed lands; the legacy source is removed once a bundled
  seed package is verified against `docs/CONTENT_INVENTORY.md`.

## Alternatives considered
- **Content in SwiftData too**: rejected for now. Packages are replaced whole, and a file is
  simpler to verify, roll back and diff than a migrated store.
- **Keep the JSON progress file**: rejected. It rewrites everything on each change and gives no
  schema migration path.
- **Migrate the JSON in place or delete it**: rejected. It is the user's only copy of V2
  progress, and keeping it costs a few KB.
- **Random UUIDs on first launch**: rejected. They break ADR-0003 and server reconciliation.
