# ADR-0019: iOS interface is built from colour blocks and ridges
- Status: Proposed
- Date: 2026-12-25
- Stream: iOS
- Amends: ADR-0012 (the scenes and map stay in the code but are no longer the home screen)

## Context
The product owner reviewed the illustrated interface (wooden signs, paper cards, drawn pictures, the
mascot on every screen) and found it basic and clownish. They pointed to recent word and party games
that rely on flat colour and large type.

## Decision
- Each location owns one flat colour (`BlockTheme`). Its lessons, celebration and home section use it.
- The signature shape is a mountain ridge (`RangeShape`). Home is the locations stacked as ridges,
  with lessons as rows that start on one tap.
- Type is one sans family: black and expanded for words and titles, plain for explanations.
- Answers are white tiles; the one main action is an ink block. No textures, shadows or gradients.
- A word's picture is the `visual` from the content (emoji, numeral or colour), drawn as an image.
  The hand-drawn pictures that covered it are removed.
- The mascot is redrawn with flat fills and one ink outline, keeping its poses and choreography. It
  marks the learner's place on home and takes part in rewards, but never appears in a question.

## Consequences
- Ink on every location colour has at least 6:1 contrast, checked by a unit test.
- `locationKey` values and their fallback (ADR-0012) are unchanged; a new location needs a colour.
- `AdventureMapView`, the scenes and the markers are only reachable from the Debug gallery. Removing
  them is an open owner decision.
- The app icon (light, dark, tinted) and the launch artwork are rendered from the app's own drawing
  code by `apps/ios/Tools/render-brand-art.sh`. Run it again after changing Sheen, the ridges or the
  colours. The earlier artwork is kept, unbundled, in `apps/ios/KashirWords/Legacy/Artwork`.
