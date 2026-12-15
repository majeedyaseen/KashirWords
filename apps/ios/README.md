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
├── Config/                      # Shared/Debug/Release.xcconfig (KW_API_BASE_URL)
├── KashirWords.xcodeproj        # single scheme: KashirWords
├── KashirWords/
│   ├── App/                     # entry point, AppContainer (DI), AppModel, LearningSession
│   ├── Configuration/           # AppConfiguration (reads Info.plist KWAPIBaseURL)
│   ├── Content/                 # domain models, ContentRepository, legacy source, SeedIdentity
│   │   └── Contract/            # Codable models matching contracts/openapi.yaml
│   ├── Persistence/             # SwiftData progress schema + repository, V2 JSON import
│   ├── Exercises/  Lessons/  Home/  Rewards/  Audio/
│   ├── DesignSystem/  Mascot/  Environments/  Motion/
│   ├── Learning/Content/        # bundled legacy JSON (lexicon, curriculum, features, economy, entitlements)
│   ├── SoundResource/           # the 61 legacy MP3 recordings (folder reference)
│   ├── Legacy/                  # old UIKit app, kept for reference, not compiled or bundled
│   └── Assets.xcassets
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
Release is empty, which turns remote content off. Never put secrets in these files.

## Content and progress

See [ADR-0009](../../docs/DECISIONS/ADR-0009-ios-local-content-and-progress.md).

- Content: `BundledContentRepository` loads a bundled contract package if one is present,
  otherwise the legacy JSON, with ADR-0003 UUIDv5 IDs. `ContentContractTests` decodes every file in
  `contracts/examples/` once it exists; until then that test is skipped.
- Progress: SwiftData at `Application Support/KashirWords/Progress.store`. On first launch after
  an upgrade, the V2 `learner-profile.json` is imported once and left untouched.

## Content preservation

`ContentInventoryTests` asserts the bundled content still matches
[`docs/CONTENT_INVENTORY.md`](../../docs/CONTENT_INVENTORY.md): 61 words (English, legacy
romanisation, visual, lesson), 6 units, 12 lessons, and 61 MP3s with the recorded byte sizes and
SHA-256 prefixes. Do not edit the legacy JSON or MP3s; new content comes from Studio.
