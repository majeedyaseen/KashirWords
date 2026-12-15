# Kashir Words — iOS app

Native SwiftUI learning game for children learning Kashmiri. Owned by the **iOS stream**
(see [`docs/IOS_IMPLEMENTATION.md`](../../docs/IOS_IMPLEMENTATION.md) and
[`docs/PROJECT_ORGANISATION.md`](../../docs/PROJECT_ORGANISATION.md)).

## Requirements

- Xcode with an iOS 17+ Simulator runtime (verified with Xcode 27.2, iOS 26.5 Simulator).
- No backend, accounts or secrets are needed: the app runs fully offline from bundled content.

## Layout

```text
apps/ios/
├── KashirWords.xcodeproj        # single scheme: KashirWords
├── KashirWords/
│   ├── Learning/                # current SwiftUI app (entry point: KashirWordsApp.swift)
│   │   └── Content/             # bundled legacy content: lexicon, curriculum, features, economy, entitlements
│   ├── SoundResource/           # the 61 legacy MP3 recordings (bundled as a folder reference)
│   ├── Assets.xcassets
│   └── *.swift, *.xib, Base.lproj/   # legacy UIKit app — kept until proven unused
├── KashirWordsTests/            # unit tests, incl. ContentInventoryTests
└── KashirWordsUITests/
```

The folders listed in the iOS brief §4 (DesignSystem, Content, Networking, …) arrive in M1.

## Build, test, run

From the repository root (pick any installed iOS Simulator; list them with
`xcrun simctl list devices available`):

```bash
xcodebuild -project apps/ios/KashirWords.xcodeproj -scheme KashirWords \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

Run only the unit tests with `-only-testing:KashirWordsTests`. To run the app, open
`apps/ios/KashirWords.xcodeproj` in Xcode and run the `KashirWords` scheme on a simulator.

## Content preservation

`ContentInventoryTests` asserts the bundled content still matches
[`docs/CONTENT_INVENTORY.md`](../../docs/CONTENT_INVENTORY.md): 61 words (English, legacy
romanisation, visual, lesson), 6 units, 12 lessons, and 61 MP3s with the recorded byte sizes and
SHA-256 prefixes. Do not edit the legacy JSON or MP3s; new content comes from Studio.
