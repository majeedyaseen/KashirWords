# Kashir Words — iOS app

Native SwiftUI learning game for children learning Kashmiri. Owned by the **iOS stream**
(see [`docs/IOS_IMPLEMENTATION.md`](../../docs/IOS_IMPLEMENTATION.md) and
[`docs/PROJECT_ORGANISATION.md`](../../docs/PROJECT_ORGANISATION.md)).

## Requirements

- Xcode with an iOS 17+ Simulator runtime (verified with Xcode 27.2, iOS 26.5 Simulator).
- Swift 6 language mode, zero warnings.
- No backend, accounts or secrets are needed: the app runs fully offline from bundled content.

## Layout

```text
apps/ios/
├── Config/                      # Shared/Debug/Release.xcconfig (API address, sync switches)
├── KashirWords.xcodeproj        # single scheme: KashirWords
├── KashirWords/
│   ├── App/                     # entry point, AppContainer (DI), AppModel, LearningSession
│   ├── Configuration/           # AppConfiguration (reads Info.plist KWAPIBaseURL)
│   ├── Content/                 # domain models, ContentRepository, legacy source, SeedIdentity
│   ├── ContentSync/             # package store, asset cache, ContentSyncService (M2)
│   ├── ProgressSync/            # installation identity (Keychain), events, ProgressSyncService (M6)
│   ├── Networking/              # HTTPTransport (only URLSession use), APIClient
│   │   └── Contract/            # Codable models matching contracts/openapi.yaml
│   ├── Persistence/             # SwiftData progress schema + repository, V2 JSON import
│   ├── Home/  LearningPath/     # home (ridge journey); the M3 map, gallery only
│   ├── Exercises/               # ExerciseEngine (plan), LessonPlayModel (play state), planner (M4)
│   ├── Lessons/                 # lesson player and one view per exercise family (M4)
│   ├── Rewards/  Achievements/  # RewardEngine, celebration, badges (M5)
│   ├── Audio/                   # word recordings, cues (haptics and synthesised notes)
│   ├── DesignSystem/  Mascot/  Environments/  Motion/
│   ├── Debug/                   # design gallery (Debug builds only)
│   ├── Learning/Content/        # bundled legacy JSON (lexicon, curriculum, features, economy, entitlements)
│   ├── SoundResource/           # the 61 legacy MP3 recordings (folder reference)
│   ├── Legacy/                  # old UIKit app, kept for reference, not compiled or bundled
│   └── Assets.xcassets
├── Tools/                       # render-brand-art.sh: draws the app icon and launch artwork
├── KashirWordsTests/
└── KashirWordsUITests/
```

## Build, test, run

From the repository root (pick any installed iOS Simulator; list them with
`xcrun simctl list devices available`):

```bash
xcodebuild -project apps/ios/KashirWords.xcodeproj -scheme KashirWords \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

Run only the unit tests with `-only-testing:KashirWordsTests`. To run the app, open
`apps/ios/KashirWords.xcodeproj` in Xcode and run the `KashirWords` scheme on a simulator.

## Configuration

`KW_API_BASE_URL` is set per build configuration in `Config/` and read at runtime as
`AppConfiguration.apiBaseURL`. Debug uses the local dev API (`http://localhost:8080/v1`);
Release is empty, so it never contacts a server. Never put secrets in these files.

| Setting | Debug | Release | Meaning |
|---|---|---|---|
| `KW_PROGRESS_SYNC` | YES | NO | Send progress events. They are queued either way |
| `KW_CONTENT_SYNC` | NO | NO | Use lessons published by the server instead of the bundled ones |

## Visual world

See [`docs/DESIGN_SYSTEM.md`](../../docs/DESIGN_SYSTEM.md) and
[ADR-0019](../../docs/DECISIONS/ADR-0019-ios-colour-block-interface.md). To review the screens, run a
Debug build with the launch argument `-KWGallery home` (other pages are listed there).
`-KWOffline YES` turns all sync off for a Debug run; the UI tests use it.

## Exercises

See [ADR-0014](../../docs/DECISIONS/ADR-0014-ios-data-driven-exercise-engine.md).

- `ExerciseEngine` turns a lesson's `exerciseSequence` into a `LessonPlan`. It is pure and seeded:
  the same lesson, learner state and seed give the same plan. All nine contract types and the
  options in `contracts/schemas/exercise-*.schema.json` are supported.
- Lessons without a sequence (the bundled ones) use `ExerciseEngine.defaultSteps`.
- Steps for the other mode are left out. Unknown types, and steps the content cannot support, are
  skipped and logged (subsystem = bundle ID, category `exercises`).
- `LessonPlayModel` holds the play state and checks answers; views only send intents.
- Try one type with `-KWGallery exercise-<type>` (for example `exercise-audioMatching`) or a whole
  lesson with `-KWGallery lesson`; add `-KWMode reader` for Words mode.

## Rewards

See [ADR-0015](../../docs/DECISIONS/ADR-0015-ios-reward-engine.md).

- `RewardEngine` decides XP, stars, badges, daily goal and streak from the content's reward
  configuration, with the same XP rules as the server. Views only show its `LessonOutcome`.
- Each play-through has an attempt ID, so repeated taps and retries are rewarded once.
- Badges, streaks and daily goals follow the feature flags. They are off in the bundled content; a
  downloaded package brings its own flags. To see them, use `-KWGallery home-rewards`, `profile` or
  `celebration`.

## Content and progress

See [ADR-0010](../../docs/DECISIONS/ADR-0010-ios-local-content-and-progress.md) and
[ADR-0011](../../docs/DECISIONS/ADR-0011-ios-remote-content-sync.md).

- Content at launch: the bundled lessons, unless `KW_CONTENT_SYNC` is on. Then: the active downloaded package, else the previous one, else bundled content
  (a bundled contract package if present, otherwise the legacy JSON with ADR-0003 IDs). No network
  is needed to launch.
- Content sync: when it is on and the build has an API base URL, `ContentSyncService` checks `/content/manifest` after
  launch, verifies and stages a new package, preloads the next two lessons' audio, and activates it
  for the next launch. Files live under `Application Support/KashirWords/Content/`.
- `ContentContractTests` decodes every `contracts/examples/<Schema>--<variant>.json` iOS models
  cover, maps package examples and checks seed hashes against the bundled MP3s; skipped until the
  examples are on the branch.
- Sync tests use `KashirWordsTests/Mocks/MockURLProtocol.swift` (a test-only HTTP double).
- Progress: SwiftData at `Application Support/KashirWords/Progress.store`. On first launch after
  an upgrade, the V2 `learner-profile.json` is imported once and left untouched.

## Progress sync

See [`docs/OFFLINE_SYNC.md`](../../docs/OFFLINE_SYNC.md) (client side) and
[ADR-0021](../../docs/DECISIONS/ADR-0021-ios-progress-queue-and-sync.md). Log: category `progress-sync`.
Checkpoint I-4 against a real API with a throwaway database:

```bash
TEST_RUNNER_KW_CHECKPOINT_API=http://localhost:18080/v1 xcodebuild -project apps/ios/KashirWords.xcodeproj -scheme KashirWords -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:KashirWordsTests/ProgressSyncCheckpointTests test
```

## Privacy

[`PRIVACY.md`](PRIVACY.md) lists what the app stores and sends, and what is still undecided. Keep it,
`KashirWords/PrivacyInfo.xcprivacy` and the texts in the app in step.

## Content preservation

`ContentInventoryTests` asserts the bundled content still matches
[`docs/CONTENT_INVENTORY.md`](../../docs/CONTENT_INVENTORY.md): 61 words (English, legacy
romanisation, visual, lesson), 6 units, 12 lessons, and 61 MP3s with the recorded byte sizes and
SHA-256 prefixes. Do not edit the legacy JSON or MP3s; new content comes from Studio.
