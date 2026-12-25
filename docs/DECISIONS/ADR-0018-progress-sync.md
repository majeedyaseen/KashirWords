# ADR-0018: Progress sync, streaks and installation sessions
- Status: Proposed
- Date: 2026-12-25
- Stream: Backend

## Context
Backend B4 adds anonymous installations (ADR-0005) and progress sync. A retry must never award XP
twice, and the server must reach the same result as the iOS reward engine (iOS ADR-0015). Comparing
the two showed gaps in contract 1.0.0-rc.2: a device away for two weeks, or one that missed a single
refresh answer, could never sync again; a play-through sent under a new event ID counted twice; and
server and device counted streaks differently.

## Decision
1. **One transaction per batch, one batch at a time per installation** (row lock). The rules are pure
   code; database indexes also enforce every once-only rule.
2. **Once per play-through, not only per event.** `lessonAttemptId` and `reviewSessionId` count once.
3. **A result is final; uncertainty is an error.** A client drops an event once it has a result. So
   when the server cannot judge (nothing published yet) it answers 503, not `rejected`.
4. **Rejected events are not stored.** One bad event never blocks the rest of a queue.
5. **Events are applied in time order** inside a batch, so a replay is recognised as one.
6. **Streaks follow the device's rule:** local days with a finished lesson, one rest day allowed. A
   learner may have no daily goal, so goals cannot drive them. `lastActiveDate` lets the app decide in
   local time when a streak has ended.
7. **Installation sessions survive long breaks and lost answers:** 400-day refresh tokens, and a used
   token can be exchanged again until its replacement has been used.
8. **Any well-formed achievement key is accepted.** The app decides badges; they earn no XP.

## Consequences
- XP is fixed when an event arrives. An older event that arrives in a later batch does not change it.
- Reuse of a stolen installation token is noticed later than for admins. Admin sessions are unchanged.
- An installation that loses its tokens starts again with a new ID; its old server copy is orphaned.

## Alternatives considered
- Re-registering an existing ID to get new tokens: anyone who learns an ID could take it over.
- Recomputing all XP from history on every sync: totals could go down in front of a child.
- Taking XP from the client: simplest, but bugs and old app versions would decide the totals.
