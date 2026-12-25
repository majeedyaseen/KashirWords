# Offline and synchronisation

Shapes and rules: `docs/API_CONTRACT.md` §3, §8 and §9. This document explains the flow. The iOS stream
owns the client section and writes it with its sync milestone.

## Server side (Backend)

### Content
The app compares `GET /content/manifest` (`ETag`) with what it has and downloads what is missing.
Published versions and files never change, so a download can stop and continue at any time.

### Progress
1. **Register once:** `POST /installations` with a random ID; keep the tokens in the Keychain. If the
   answer is lost, register again with a new ID.
2. **Queue events on the device** with a random `eventId`, the content version in use and, for a
   finished lesson, `localDate`. Learning never waits for the network.
3. **Send** the oldest events first, up to 500, to `POST /progress/sync`.
4. **On 200**, remove every event that has a result. `accepted`, `duplicate` and `rejected` are final.
5. **On a timeout, 429 or 5xx**, send the same events again later, with increasing pauses.
   `429` carries `Retry-After`.
6. **On 401**, refresh the tokens and try again. Repeating a refresh after a lost answer is safe.
7. **Reconcile:** the `snapshot` in the answer is the server's view after the batch.

| Situation | Result |
|---|---|
| Same batch sent twice, or twice at the same time | Second is `duplicate`; XP unchanged |
| Same play-through under a new `eventId` | `rejected`, `already_recorded` |
| Lessons from an offline week | Applied in time order; the streak uses each lesson's `localDate` |
| Content was updated or rolled back meanwhile | Rewards of the `contentVersion` in the event |
| Wrong device clock | More than 24 h ahead → `occurred_in_future`; behind → accepted as sent |

Conflicts cannot arise between devices, because progress belongs to one installation. Between device
and server: XP is the server's total; stars and accuracy are the best result.

## Client side (iOS)

Reasons: `docs/DECISIONS/ADR-0021-ios-progress-queue-and-sync.md`. Code: `apps/ios/KashirWords/ProgressSync/`
and `Persistence/ProgressQueue.swift`.

### Queue
A finished lesson saves its progress and its events in one step: one `exerciseAnswered` per question,
`lessonCompleted`, then `reviewCompleted`, `achievementUnlocked` and `dailyGoalMet` if they apply. The
play-through's ID is both `lessonAttemptId` and `reviewSessionId`. `localDate` is the Gregorian day in
the learner's time zone. Names, avatars and device details are never part of an event. Progress from
before sync existed is queued once as `legacyProgressImported`, with completed bundled lessons only.

### When it sends
When the app becomes active, after a finished lesson, and by itself after a pause. Nothing is sent, and
no installation is registered, while the queue is empty. `KW_PROGRESS_SYNC` turns sending on per build.

### One sync
1. Open a session: use the stored tokens, refresh them if they end within a minute, or register if
   there are none or they belong to other progress. New tokens are stored before they are used.
2. Send the oldest events: at most 200 and 900 KB per request, exactly as queued.
3. Remove every event with a result, and take over the snapshot, in one save. Repeat until empty.

| Answer | What the app does |
|---|---|
| 200 | Removes answered events; XP = server total + XP still waiting; best stars and accuracy |
| None, 429, 5xx | Keeps everything; tries again after 5 s, doubling to 15 min (1 min without a connection), or `Retry-After` if longer |
| 401 | Refreshes once and repeats; if the refresh is refused, registers again |
| 413, 422 | Halves the request; gives up a single event the server still cannot take |

### A new installation for existing progress
Tokens can be lost while progress stays, for example after a restore from a backup. The app then
registers again and replaces the queue with one `legacyProgressImported` event that holds everything
earned so far, because the new installation starts empty and the old queue may already be counted there.

### Lessons from the server
`KW_CONTENT_SYNC` is off in every build: the app uses its bundled lessons and sends `contentVersion` 0.

### Tests
`ProgressSyncTests` covers the rules above with a mock server. `ProgressSyncCheckpointTests` repeats
them against a real API (checkpoint I-4); it is skipped unless `TEST_RUNNER_KW_CHECKPOINT_API` names
one. Use a throwaway database.

### Offline matrix (checked in the simulator, iOS M7)

| Situation | Result |
|---|---|
| First launch without a server | Opens, a whole lesson can be played, progress is saved |
| Release build (no server address) | Same; no network connection is opened |
| Upgrade from V2 without a server | V2 progress is there, new lessons add to it, everything waits |
| Server back | The queue is sent at the next launch or return; app and server totals agree |
| Launching again after that | Nothing is counted twice |
| Damaged progress file | Failure screen, the file is left alone, "Try again" works once it is readable |
| Lost answers, expired tokens, slow or refusing server | `ProgressSyncTests` and checkpoint I-4 |
