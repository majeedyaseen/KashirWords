# ADR-0021: iOS queues progress events with the progress itself and syncs them in the background
- Status: Proposed
- Date: 2026-12-25
- Stream: iOS

## Context
Lessons must work without a network, and XP must never be counted twice or lost (master plan §8,
ADR-0018). A sync can stop at any point: before the request, after the server has counted it, or
after the tokens are gone. A device can also be restored from a backup, or the app deleted and
installed again, while the Keychain and the progress store do not travel together.

## Decision
- **One save.** The events of a finished lesson are written in the same SwiftData save as the
  progress they report (`ProgressSchemaV2`, a lightweight migration that leaves the M1 tables alone).
  The JSON is stored as written, so a repeat is byte for byte the same.
- **Always queue, send when allowed.** Events are queued in every build. `KW_PROGRESS_SYNC` decides
  whether they are sent: on in Debug, off in Release until there is a production API.
- **Identity belongs to the progress store.** The store remembers which installation it reports to.
  Tokens in the Keychain that belong to another installation are not used, so progress of a deleted
  app does not come back. Items are for this device only and never in a backup.
- **A baseline moves progress.** `legacyProgressImported` carries everything earned so far in two
  cases: progress from before sync existed, and a new installation replacing one that already held
  part of the progress. In the second case it replaces the queue, so nothing is counted twice.
- **The server's total wins.** Shown XP = server total + XP of events still waiting. Stars, accuracy,
  completed lessons and badges are the best of both.
- **Pauses.** 5 s, doubling, with chance in them; at most 15 minutes when the server has trouble and
  1 minute when it cannot be reached. `Retry-After` is respected. Opening the app or finishing a
  lesson does not shorten a pause.
- **A request refused as a whole** (413, 422) is halved until the event at fault is alone, and only
  that one is given up.
- **Served lessons have their own switch**, `KW_CONTENT_SYNC`, which is off. The bundled lessons stay
  until the owner decides otherwise. While it is off, a package downloaded earlier is not used.

## Consequences
- After moving to a new installation the server's streak starts again, because the baseline has no
  days. Streaks are switched off today.
- XP of an event the server refuses for good disappears from the total at the next sync. The app
  only creates valid events; a device clock more than a day ahead is the known way to get there.
- Without sync the queue grows by about 4 KB per lesson and is kept.
- A lost answer to a registration leaves an empty installation on the server.
- Answers in word building are not sent one by one, as the contract has no exercise type for it. They
  count in `lessonCompleted`.

## Alternatives considered
- *A separate queue file:* a crash between two saves would lose or repeat XP.
- *Deriving events from the profile when syncing:* it does not know single play-throughs.
- *Background tasks (`BGTaskScheduler`):* sending when the app opens is enough for one device.
