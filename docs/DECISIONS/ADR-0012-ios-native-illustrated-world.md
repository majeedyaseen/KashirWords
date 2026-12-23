# ADR-0012: iOS draws the illustrated world natively, keyed by `locationKey`
- Status: Proposed
- Date: 2026-12-24
- Stream: iOS

## Context
The master plan (§4.1–4.5) asks for an original animated mascot and layered Kashmiri environments
drawn natively. Units come from content packages, whose `locationKey` is an optional free string.

## Decision
- Scenes, mascot and icons are SwiftUI shapes and Canvas drawings; no image or animation files.
- The mascot is a pose struct sampled from per-state keyframe timelines. Poses are pure functions
  of time, so choreography is unit-tested and Reduce Motion can show one representative pose.
- The app recognises six `locationKey` values: `dalLake`, `chinarGarden`, `snowyMountains`,
  `village`, `flowerMeadows`, `himalayanAdventure`. Anything else falls back to the legacy unit
  mapping, then to a location chosen by position, so new content always has a scene.
- "In progress" is a lesson record without `completedAt`; the progress schema does not change.

## Consequences
- Art scales to any size, adds nothing to downloads and can react to state.
- A new location needs an app release; older apps show a fallback scene.
- Studio and Backend need the six keys above to choose a location deliberately.
