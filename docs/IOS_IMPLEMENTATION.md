# iOS Implementation Brief — `apps/ios`

> **Authoritative source of truth:** [`MASTER_BUILD_PLAN.md`](MASTER_BUILD_PLAN.md) (§1, §4, §7, §8, §9, §10, §12).
> Also read: [`PROJECT_ORGANISATION.md`](PROJECT_ORGANISATION.md), [`CONTENT_INVENTORY.md`](CONTENT_INVENTORY.md),
> [`contracts/README.md`](../contracts/README.md), [`DECISIONS/`](DECISIONS/).
> If this brief conflicts with the master plan, the master plan wins — record it in an ADR.

## 1. Product scope

A native, offline-first Kashmiri learning game for children: an illustrated Kashmiri world, an
original animated mascot, a vertical adventure map of 6 locations / 12 lessons, a data-driven
exercise engine (9 exercise types, Pictures and Words modes), rewards (XP, stars, achievements,
gentle streaks, daily goals), native audio and haptics, full accessibility, server-delivered
content with atomic offline activation, and an idempotent progress event queue.

Out of scope: admin features, learner accounts with personal data (ADR-0005), ads, chat, public
profiles, subscriptions (stay feature-flagged off).

## 2. Technology stack

| Concern | Choice |
|---|---|
| Language / UI | Swift 6 language mode, SwiftUI (iOS 17+, already the app target's deployment target) |
| Architecture | MVVM + repositories + services, protocol-based dependency injection |
| Persistence | SwiftData for content metadata + progress (or a justified alternative via ADR) |
| Assets | Versioned file cache in Application Support; metadata in the local store |
| Networking | `URLSession` async/await; base URL from `.xcconfig` per build configuration |
| Audio / haptics | AVFoundation (`AVAudioPlayer`), UIKit feedback generators |
| Motion | KeyframeAnimator, PhaseAnimator, Animatable shapes, GeometryEffect, matchedGeometryEffect, Canvas + TimelineView |
| Tests | XCTest / Swift Testing, UI tests, simulator screenshots for visual milestones |
| Contract | `contracts/openapi.yaml`, fixtures in `contracts/examples/`, seed in `contracts/seed/` |

## 3. Architecture

```text
Views (SwiftUI, small, no networking)  ─ observe ─▶  ViewModels (@Observable, @MainActor)
                                                          │
          ┌───────────────────────────────┬───────────────┴───────────────┬──────────────────┐
   ContentRepository              ProgressRepository              GameplayEngine        RewardEngine
   (active package, lookup)      (local events, snapshot)        (exercise generation)  (XP/stars/achievements,
          │                               │                       pure, deterministic     pure, config-driven,
   ContentSyncService             ProgressSyncService              with injected RNG)     duplicate-safe)
   (manifest diff, download,      (queue, retry, backoff,
    checksum, atomic activate)     idempotent upload)
          │                               │
   APIClient ── URLSession        AssetCache (versioned dirs)      AudioService · HapticsService
```

Rules: no `URLSession` in views; scoring/reward rules only in `RewardEngine`; unknown exercise types
decoded as `.unsupported(rawValue)` and skipped + logged; every service behind a protocol with a
test double.

### Offline content lifecycle (master plan §8)
1. Launch from the active local package (first install: bundled seed package from `contracts/seed`).
2. When online, fetch `/v1/content/manifest` (ETag). 3. Compare versions / `minimumClientSchemaVersion`.
4. Download package JSON, verify SHA-256. 5. Download required assets (policy: lesson-on-demand +
preload next lesson), verify size + SHA-256. 6. Write into `Packages/<version>.staging/`.
7. Atomically rename to `Packages/<version>/` and switch the active pointer.
8. Only then delete packages older than the previous valid one. **Never delete the last valid
package before the new one is verified.** Interrupted downloads resume/retry.

## 4. Folder structure (after M0)

```text
apps/ios/
├── KashirWords.xcodeproj
├── Config/                     # Debug.xcconfig / Release.xcconfig (API_BASE_URL)
├── KashirWords/
│   ├── App/                    # KashirWordsApp, dependency container, scene setup
│   ├── DesignSystem/  Environments/  Mascot/  Motion/
│   ├── Home/  LearningPath/  Lessons/  Exercises/  Rewards/  Achievements/  Profile/
│   ├── Content/  Networking/  Persistence/  Audio/  AssetCache/  Configuration/
│   ├── Resources/
│   │   ├── SeedContent/        # bundled copy of contracts/seed (added in M1)
│   │   └── Assets.xcassets
│   ├── SoundResource/          # legacy MP3s — preserved until seed migration is proven
│   ├── Learning/               # existing SwiftUI code — refactored into the folders above over time
│   └── Legacy/                 # UIKit files (MainViewController, storyboards…) once proven unused
├── KashirWordsTests/
├── KashirWordsUITests/
└── README.md
```

Existing code to reuse (V2_Attempt): `Learning/MascotView.swift`, `SceneryViews.swift`,
`MotionEffects.swift`, `DesignSystem.swift`, `GameplayEngine.swift` (`LessonComposer`,
`AchievementEvaluator`, `ParentGate`), `ProgressStore.swift`, `ContentRepository.swift`,
`LearningModels.swift`, and 627 lines of existing tests. Refactor; do not rewrite blindly.

## 5. Responsibilities

- Everything under `apps/ios/**` (and, until M0 lands, `KashirWords/`, `KashirWords.xcodeproj`,
  `KashirWordsTests/`, `KashirWordsUITests/` at the repo root).
- `docs/DESIGN_SYSTEM.md`, client side of `docs/OFFLINE_SYNC.md`, iOS section of root `README.md`.
- Preserve all 61 MP3s and the legacy JSON until the seed package is bundled and a test proves
  every word + audio mapping (byte-identical SHA-256 vs `CONTENT_INVENTORY.md`).

## 6. Dependencies

| Needs | From | When | Until then |
|---|---|---|---|
| `contracts/seed/` package | Backend B2 | iOS M1 | Write the seed adapter against the legacy JSON, behind the same protocol |
| Contract v1.0 + examples | Backend B1/B2 (I-1) | iOS M2 | Use `contracts/openapi.yaml` v0.1 draft; label as draft |
| Running local API | Backend B3 | iOS M2 integration test | URLProtocol-based mock in tests only |
| Progress sync endpoint | Backend B4 | iOS M6 | Queue events locally; sync disabled by flag |
| Verified Kashmiri script forms, images, illustrations of new words | Human editors via Studio | later | Use legacy roman forms + `visual` descriptors; never invent |

## 7. Implementation milestones

Branch per milestone: `ios/<slug>`. Visual milestones require simulator screenshots inspected by you.

| ID | Milestone | Exit criteria |
|---|---|---|
| **M0** | `ios/m0-move-to-apps-ios`: `git mv KashirWords KashirWords.xcodeproj KashirWordsTests KashirWordsUITests apps/ios/` in one commit (no content edits); fix only what the move breaks; add `apps/ios/README.md`, iOS section in root README; add `ContentInventoryTests` asserting 61 words, 6 units, 12 lessons, 61 existing MP3s with the checksums from `CONTENT_INVENTORY.md` | `xcodebuild build test` green on a simulator; `git log --follow` shows history kept; app launches (screenshot) |
| **M1** | `ios/m1-architecture-foundation`: folders per §4, DI container, protocols, Swift 6 language mode (fix concurrency warnings), content models matching the contract (writtenForms, UUIDs, legacyKey), seed package loader, SwiftData persistence | Existing screens still work on the new repositories; decoding tests for all `contracts/examples` |
| **M2** | `ios/m2-remote-content`: APIClient, manifest comparison, package + asset download, checksum verification, staging + atomic activation, cache size management | Tests for offline launch, interrupted download, bad checksum, keep-last-valid. **Checkpoint I-3** against local backend |
| **M3** | `ios/m3-visual-world`: design system, original mascot (all 9 states, choreographed), layered Kashmiri environments (Dal Lake, Chinar Garden, Snowy Mountains, Village, Flower Meadows, Himalayan Adventure), immersive home, adventure map with 5 lesson states, ambient motion with Reduce Motion | Screenshots of every state reviewed against plan §4.1–4.5; VoiceOver labels present |
| **M4** | `ios/m4-exercise-engine`: data-driven engine, 9 exercise types, both learning modes, only content-supported exercises, unknown types skipped | Exercise generation + correct/incorrect tests for both modes |
| **M5** | `ios/m5-rewards`: RewardEngine (XP, stars, achievements, daily goal, gentle streaks, unlocks, review rewards), duplicate-reward prevention, completion + achievement + location-unlock choreography, haptics, audio states | Reward + duplicate-tap tests; screenshots/screen recordings of sequences |
| **M6** | `ios/m6-progress-sync`: installation identity (Keychain), local event queue, idempotent sync with retry/backoff, reconciliation | Retry/idempotency tests. **Checkpoint I-4** |
| **M7** | `ios/m7-release-readiness`: accessibility audit, Dynamic Type, contrast, fresh install vs upgrade from V2 data, offline matrix, privacy review notes | Every screen inspected in simulator; report lists limitations |

## 8. Testing requirements

From master plan §10 (iOS): content decoding; content version migrations; local and remote
repository behaviour (mocks for remote); offline launch; asset checksum validation; audio fallback;
exercise generation; correct and incorrect answers; XP and star calculations; duplicate reward
prevention; achievement unlocking; progress persistence; progress sync retry and idempotency; both
learning modes; feature flags; unknown exercise types; all 61 words and MP3 mappings.

Commands (adjust simulator name to one installed):

```bash
xcodebuild -project apps/ios/KashirWords.xcodeproj -scheme KashirWords -destination 'platform=iOS Simulator,name=iPhone 16 Pro' test
```

Visual work is never "done" on compilation: launch in the simulator, capture screenshots, inspect them.

## 9. Acceptance criteria

- Feels like a professionally designed game with an original mascot and Kashmiri identity.
- Polished, choreographed motion; respects Reduce Motion.
- Genuinely engaging exercises in both modes using only verified/legacy content.
- Fully usable offline from first launch; content updates activate atomically.
- Receives content from the backend without an App Store release; saves progress reliably.
- No admin credentials, storage secrets or production URLs in source.

## 10. Working independently

- Touch only iOS-owned paths. Never edit `services/api`, `apps/studio`, or `contracts/**` directly —
  propose contract changes via a `contract/*` branch or a cross-stream request.
- Until the backend exists, develop against the bundled seed and test doubles; label them as such.
- Do not invent words, translations, transliterations, Kashmiri script, pronunciations or images.
- Do not delete legacy UIKit code or MP3s until a test proves they are unused / migrated.
- Use the iOS Simulator for verification; take screenshots for every visual milestone.

## 11. Integration requirements

- Decode every file in `contracts/examples/` in unit tests (keeps you in sync with the contract).
- Bundle `contracts/seed/` unchanged as the first-install package (ADR-0003 IDs).
- Key assets by asset ID + SHA-256, not URL.
- Render `Arab` (RTL) and `Deva` written forms when present; hide missing scripts (ADR-0004).
- Progress events follow `ProgressEvent` in the contract; `eventId` generated once and persisted
  before first upload attempt.
