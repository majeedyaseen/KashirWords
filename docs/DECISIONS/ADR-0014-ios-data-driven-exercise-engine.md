# ADR-0014: iOS plans lessons with a pure, data-driven exercise engine
- Status: Proposed
- Date: 2026-12-24
- Stream: iOS

## Context
The contract gives each lesson an `exerciseSequence` of typed steps with options. The V2 app ignored
it and composed lessons from `exerciseCount`, inside one large view. Bundled lessons have no sequence.

## Decision
- `ExerciseEngine.makePlan` maps steps to activities. It is pure: seed, clock, learner statistics and
  recording availability are inputs. `LessonPlayModel` owns play state and answer checking.
- Content decides what is possible. A question is made only if every word in it has the face it shows
  (picture, recording on this device, learner-visible written form, translation). Otherwise the step
  is skipped and reported. Unknown types are skipped and reported too.
- A word without a picture or recording is now kept in the lexicon and used by the exercises that
  do not need the missing part. Words still need a translation and a learner-visible written form.
- Two words that share a translation, a spelling or a picture are never offered against each other.
- A lesson with no sequence, or whose sequence yields nothing, uses a default mix per mode: Pictures
  leans on listening, pictures and memory; Words on written forms, dragging, building and quick rounds.
- While a `wordDiscovery` step is still ahead, only words already met are asked.
- Boards score one answer per word instead of one per board. Discovery is never scored. In memory, a
  mismatch counts against a word only if the learner had already seen where its partner was.
- Word building has no contract type, so only default lessons include it.

## Consequences
- Editors control lessons without an app release; new types need one and are skipped until then.
- Lessons with boards record more answers, so they can earn somewhat more XP than in V2. The rates
  are unchanged; the reward milestone (M5) should confirm the balance.
- Once the seed package is served, legacy lessons follow its listening and picture steps only, without
  discovery or matching, unless editors add them.
