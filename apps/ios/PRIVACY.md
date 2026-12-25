# iOS privacy review

State of the app at iOS M7, for the owner's privacy policy and App Store answers. It describes what
the code does; it is not a policy or legal advice. The server side is in
[`docs/SECURITY.md`](../../docs/SECURITY.md). Update this file, `PrivacyInfo.xcprivacy` and the texts
in the app together.

## Stored on the device

| Data | Where |
|---|---|
| Nickname (optional), Sheen's coat colour, learning mode, daily goal | `Progress.store` |
| XP, stars, lesson and word results, streak days, badges | `Progress.store` |
| Learning events waiting to be sent | `Progress.store`; in builds without sync they are kept and never sent |
| Progress from the old app (V2) | `learner-profile.json`, read once and left untouched |
| Sound and vibration switches | `UserDefaults` |
| Random installation ID and its tokens, only with sync | Keychain, this device only |

- The files are in `Application Support/KashirWords`. They are part of the phone's own backup, so a
  parent's iCloud or computer backup includes the nickname. The app itself never sends it.
- Deleting the app deletes the files. The Keychain entry can stay; a new install discards it.
- There is no button in the app that erases progress.

## Sent by the app

| Build | What is sent |
|---|---|
| **Release (today)** | **Nothing.** It has no server address and sync is off. |
| Debug, or a future Release with sync on | See below |

When sync is on, the app sends to our server only, at launch, on return to the app, after a finished
lesson, and on automatic retries:

- a random installation ID made on the device, the platform (`ios`) and the app version;
- for each answer: lesson, word, exercise type, right or wrong, time;
- for each finished lesson or review: results, stars, XP, learning mode, the learner's local date;
- goals met and badges, if those features are on;
- once, after an upgrade: the total XP and lesson results from before.

It never sends the nickname, coat colour, contacts, location, advertising or device identifiers. As
with any connection, the server sees the IP address, and iOS adds the app and system version.
Lesson downloads are off in every build; they would send no learner data.

There are no analytics, advertising, tracking, crash reporting, third-party packages or permission
requests.

## Privacy manifest (`PrivacyInfo.xcprivacy`)

| Entry | Why |
|---|---|
| Tracking: no | Nothing is combined with other companies' data |
| Collected: User ID, linked, app functionality | The installation ID |
| Collected: Gameplay content, linked, app functionality | Lesson results, kept under that ID |
| `UserDefaults`, reason CA92.1 | The app's own switches |
| File timestamps, reason C617.1 | Tidying the app's own download cache |

It declares what the app sends **when sync is on**, so it also covers a later Release. While Release
sends nothing, it says more than happens. The App Store's privacy questions must be answered for the
build actually submitted.

"Linked" is the cautious choice: the ID is random, but results are kept together under it.

## Texts in the app

| Text | Checked against |
|---|---|
| Profile: "This app never sends your name." | The nickname is in no event or request (test and database check) |
| For grown-ups: "No account is required. The app never sends the name. When sync is on, lesson results are sent with a random number instead." | The events above |

M7 replaced "Your name stays on this device", which was not true for phone backups.

Email, LinkedIn and Twitter links are now behind a multiplication question for grown-ups.

## Open: the owner decides

1. **How long** the server keeps learning data, and data of installations no longer used.
2. **How a parent can have it deleted.** There is no server endpoint and no button. A random ID also
   means a parent must be able to find or show it.
3. **Parental consent** for sync, by region (for example COPPA and GDPR for children), and whether
   sync may be on by default.
4. The **App Store category and age rating**; the Kids Category has stricter rules.
5. A **privacy policy** at a public address, linked in the App Store and for grown-ups in the app.
6. Confirming ADR-0005 (anonymous installations), still "Proposed".

Until 1 to 3 are decided, keep `KW_PROGRESS_SYNC` off in Release.
