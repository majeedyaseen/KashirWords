# ADR-0015: iOS settles rewards in one pure engine that follows the server's XP rules
- Status: Proposed
- Date: 2026-12-24
- Stream: iOS

## Context
Rewards must be data-driven, central, and never paid twice (master plan §4.6). The server derives XP
from events (`docs/API_CONTRACT.md` §9), so different rules on the device would make totals jump after
the first sync (M6). V2 paid the review bonus per word; the contract pays it once per review session.

## Decision
- `RewardEngine.settle` is the only place that gives XP, stars, badges, goal progress and streaks.
  It is pure: configuration, flags, clock and calendar are inputs.
- XP: right answers × `xpPerCorrect`, plus `perfectLessonBonus`, both scaled by `replayXpScale` on a
  replay; plus `reviewBonus` once per session. In a first play-through any remembered review word earns
  it. In a replay a word that was due must be remembered, and the lesson must last have been finished
  on an earlier day, so a lesson cannot be repeated for points.
- Every play-through has an attempt ID. The repository returns the first outcome for a repeated ID.
  IDs are kept in memory, because an attempt cannot outlive its screen. M6 stores them with events.
- Reward configuration comes from the package: the one with key `default`, or the lesson's own
  `rewardConfigurationId`. Feature flags also come from the package; missing flags are off. Bundled
  content keeps the bundled files, where badges, streaks and daily goals are off.
- Badges are data: a measure and a target. Their IDs are the contract's `achievementKey`s.
- Streaks count days of learning and allow one rest day. A streak that ended is not shown or
  mentioned. Daily goals are optional and can be removed.
- The celebration is a script (`CelebrationScript`) that views play. Buttons work from the start.
- Cues combine a haptic and a short synthesised sound. Wrong answers have no sound.

## Consequences
- First play-throughs with several review words earn less than in V2 (5 XP instead of 5 per word).
- The contract drives `currentStreakDays` from `dailyGoalMet`, while the device counts days with a
  finished lesson. The two must be reconciled before M6 shows a server streak.
