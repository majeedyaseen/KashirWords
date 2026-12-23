# iOS design system

Owned by the iOS stream. Everything is drawn in SwiftUI; there are no image assets or bundled fonts.
Code: `apps/ios/KashirWords/{DesignSystem,Mascot,Environments,LearningPath}`.

## Principles
- The world is the interface: home is a full-bleed map, not a list of cards.
- Materials come from Kashmir: walnut boards, handmade paper with gold thread, papier-mâché
  scallops, pinjrakari lattice, river stone.
- State is shown by shape and glyph as well as colour.
- Motion has a reason and a sequence: anticipation, action, follow-through, settle.

## Tokens
| Kind | Where | Notes |
|---|---|---|
| Colour | `KW` | Brand (saffron, pine, lake, chinar, gold), landscape and mascot palettes |
| Type | `KWType` | Serif for display, titles and headings; rounded for body, labels, counters. All follow Dynamic Type |
| Space | `KWSpace` | 4–32 pt; `touch` = 44 pt minimum target |
| Motion | `KW.press`, `.gentle`, `.bouncy` | Springs for direct manipulation only; sequences use keyframes |
| Glyphs | `Glyphs.swift` | Star, sparkle, play, check, lock, crown, chinar leaf |
| Surfaces | `PaperPanel`, `WoodenSign`, `ScallopShape`, `LatticeBand` | |

## Mascot: Sheen
A snow-leopard cub in a saffron pheran with a chinar leaf behind one ear. `MascotPose` lists every
joint; `MascotState.timeline` holds hand-tuned keyframes (one-shot intro, then a seamless loop);
`SheenRig` draws a pose. Blinking is layered on top.

States: idle, lookingAround, waving, thinking, surprised, encouraging, jumping, dancing, celebrating.

## Locations
`EnvironmentKind` raw values are the `locationKey`s the app understands. An unknown or missing key
falls back to the legacy unit mapping, then to a location by position (ADR-0012).

| `locationKey` | Legacy unit | Ambient motion |
|---|---|---|
| `flowerMeadows` | vegetables | petals, cloud |
| `village` | relations | chimney smoke, cloud |
| `snowyMountains` | numbers | snowfall |
| `chinarGarden` | fruits | falling leaves, fountains |
| `dalLake` | colors | ripples, shikara |
| `himalayanAdventure` | animals | mist, eagle |

## Lesson states
| State | Marker |
|---|---|
| Locked | Grey river stone, padlock. Tapping explains how to open it |
| Available | Saffron medallion, play, pulsing glow |
| In progress | Paper medallion, half ring, play |
| Completed | Pine medallion, tick, stars earned |
| Perfect | Gold medallion, crown, three stars, twinkles |

After a lesson the map plays in order: marker pops, trail lights up, Sheen celebrates, the map
travels on, and the mist lifts if a new location opened.

## Lesson cards

- Every answer, tile and board uses `CardSurface`: paper with a thick lower edge. Its `CardTone`
  (plain, selected, correct, wrong, faded) carries the state; VoiceOver gets the same state as a value.
- `FlipCard` turns in 3D, or cross-fades with Reduce Motion. The unseen side is hidden from
  assistive technologies.
- Right answer: the card dips, leaps and turns over to show the word with its picture, then
  `GoldThread` is sewn around it and sparkles land. Wrong answer: a small shake, the card blushes,
  and the right card turns over. No red crosses and no failure sound.
- Matching can always be done by dragging or by tapping a card and then its place.
- The feedback panel shows picture, word, meaning and a replay button, and never covers the right answer.
- Quick rounds pause when the app is in the background and are untimed with VoiceOver.

## Accessibility
- Reduce Motion: ambient motion and loops stop, Sheen holds a representative pose, changes apply at once.
- Ambient motion also stops off screen and in locked locations.
- Markers announce title and state; signs are headings that describe the scene.
- Map signs, name plates and the home bars cap their text growth; the lesson card repeats the title larger.

## Reviewing the art (Debug builds)
Launch with `-KWGallery <page>`: `mascot`, `scenes`, `scenes2`, `markers`, `map`, `map-end`,
`home`, `home-finish`. Demo progress is made up and stays in memory.
