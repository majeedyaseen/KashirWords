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

## Accessibility
- Reduce Motion: ambient motion and loops stop, Sheen holds a representative pose, changes apply at once.
- Ambient motion also stops off screen and in locked locations.
- Markers announce title and state; signs are headings that describe the scene.
- Map signs, name plates and the home bars cap their text growth; the lesson card repeats the title larger.

## Reviewing the art (Debug builds)
Launch with `-KWGallery <page>`: `mascot`, `scenes`, `scenes2`, `markers`, `map`, `map-end`,
`home`, `home-finish`. Demo progress is made up and stays in memory.
