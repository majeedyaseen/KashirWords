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

_To be written by the iOS stream (M6)._
