# iOS design system

Owned by the iOS stream. Everything is drawn in SwiftUI; there are no bundled fonts, and the only
images are the app icon and launch artwork, rendered from the same code (`apps/ios/Tools`).
Code: `apps/ios/KashirWords/DesignSystem`. The reasons are in ADR-0019.

## Principles
- One flat colour per place, one very large thing to read, one obvious thing to press.
- Mountain ridges are the only ornament. No textures, shadows, gradients or decorative borders.
- The word's own picture from the content is the illustration.
- State is shown by shape and glyph as well as colour.
- Motion has a reason and a sequence: anticipation, action, follow-through, settle.

## Tokens
| Kind | Where | Notes |
|---|---|---|
| Place colour | `BlockTheme`, `\.blockTheme` | Ground colour and ridge seed per location; `.paper` outside a location |
| Ink, cream | `KW.ink`, `KW.cream` | Text and main actions. The other `KW` colours belong to the mascot and the older scenes |
| Type | `KWType`, `HeroText` | Black expanded sans for words and titles, plain sans for the rest. All follow Dynamic Type |
| Space | `KWSpace` | 4–32 pt; `touch` = 44 pt minimum target |
| Motion | `KW.press`, `.gentle`, `.bouncy` | Springs for direct manipulation only; sequences use keyframes |
| Shapes | `RangeShape`, `Glyphs.swift` | Ridge; star, sparkle, play, check, lock, crown, chinar leaf |

| Location | Colour |
|---|---|
| `flowerMeadows` | A6D854 |
| `village` | FF9147 |
| `snowyMountains` | 8FC7FF |
| `chinarGarden` | FF6B57 |
| `dalLake` (also Profile) | 3CCBB8 |
| `himalayanAdventure` | B09AFF |

## Mascot: Sheen
A snow-leopard cub: white, one thick ink outline, round spots and a ringed tail. The ink pheran has a
mountain ridge along its hem. The ridge, the cuffs and the chinar leaf behind the ear take the colour
the learner picks (`SheenPheran`, read from `\.sheenAccent`). Only flat fills: no gradients.

`MascotPose` lists every joint; `MascotState.timeline` holds hand-tuned keyframes (one-shot intro,
then a seamless loop); `SheenRig` draws a pose. Blinking is layered on top.
States: idle, lookingAround, waving, thinking, surprised, encouraging, jumping, dancing, celebrating.

Where Sheen appears: first launch, standing on the current place on home (celebrating a finished
lesson), the profile button and Profile, the celebration, a new place, loading and leaving a lesson.
Never in a question, where the word is the only picture, and not at accessibility text sizes on
screens where the space is needed for text.

## Locations
`EnvironmentKind` raw values are the `locationKey`s the app understands. An unknown or missing key
falls back to the legacy unit mapping, then to a location by position (ADR-0012).

The ambient motion belongs to the illustrated scenes, now shown only in the Debug gallery.

| `locationKey` | Legacy unit | Ambient motion |
|---|---|---|
| `flowerMeadows` | vegetables | petals, cloud |
| `village` | relations | chimney smoke, cloud |
| `snowyMountains` | numbers | snowfall |
| `chinarGarden` | fruits | falling leaves, fountains |
| `dalLake` | colors | ripples, shikara |
| `himalayanAdventure` | animals | mist, eagle |

## Home and lesson states
Home (`RidgeJourney`) stacks the locations as ridges and opens at the current one. "Carry on" at the
foot always starts the next lesson.

| State | Row |
|---|---|
| Locked | Pale row, padlock. Tapping explains how to open it, tapping again closes it |
| Available, in progress | Ink row with a play button; "In progress" when started |
| Completed | Pale row with the stars earned |

## Lesson cards

- Every answer, tile and board uses `CardSurface`: a flat white tile. Its `CardTone`
  (plain, selected, correct, wrong, faded) carries the state; VoiceOver gets the same state as a value.
- `FlipCard` turns in 3D, or cross-fades with Reduce Motion. The unseen side is hidden from
  assistive technologies.
- Right answer: the card dips, leaps and turns over to show the word with its picture, then
  an ink outline (`GoldThread`) is drawn around it. Wrong answer: a small shake, the card blushes,
  and the right card turns over. No red crosses and no failure sound.
- Matching can always be done by dragging or by tapping a card and then its place.
- The feedback panel shows picture, word, meaning and a replay button, and never covers the right answer.
- Quick rounds pause when the app is in the background and are untimed with VoiceOver.

## Rewards
- The finish is a sequence (`CelebrationScript`): stars drop into their seats one by one,
  sparkles fly from the stars to the XP counter, the counter runs, the goal ring fills. Then one page
  for new badges (the medal spins in) and one for a new place (its ridge
  rises in its own colour).
- Nothing holds the learner back: buttons work from the first moment and a tap skips to the end.
- `BadgeMedal`: a flat coloured disc with one emblem per badge. Badges still to come are
  outlines, with progress. They are never described as missed.
- A replay that earns no XP says "Practice keeps words fresh", never "+0".
- Copy about streaks and goals only reports what was done. No countdowns, warnings or lost streaks.

## Sound and touch
- `Cue` lists every moment that is heard or felt. Sounds are plucked notes on one five-note scale,
  rendered on the device; there are no sound files besides the word recordings.
- A wrong answer is a soft tap without a sound. A word is spoken just after its cue, not over it.
- A page that opens with a Kashmiri word, seen or heard, says it. A page that asks for the Kashmiri
  word stays quiet until it is answered, so the sound never gives the answer away.
- Both can be switched off in Profile. Words are always spoken.
- The listen button shows when a recording is playing and when it could not be played.

## Accessibility
- The app is light only (`UIUserInterfaceStyle`, ADR-0022): the palette has no dark version.
- Cards that hold buttons must fit or scroll at the largest text size; nothing is cut off.
- Reduce Motion: ambient motion and loops stop, Sheen holds a representative pose, changes apply at once.
- Ambient motion also stops off screen and in locked locations.
- Lesson rows announce title and state; location names are headings.
- Pictures are images with the English meaning as their label, never text.

## Reviewing the art (Debug builds)
Launch with `-KWGallery <page>`: `mascot`, `scenes`, `scenes2`, `markers`, `map`, `map-end`,
`home`, `home-finish`, `home-rewards`, `celebration`, `celebration-badges`, `celebration-place`,
`celebration-replay`, `profile`, `grown-ups`, `goal`, `welcome`, `failed`, `home-error`, `exercise-<type>`. Demo progress is made up and stays in memory.
