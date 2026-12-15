# ADR-0004: Kashmiri written forms — Perso-Arabic and Devanagari
- Status: Accepted
- Date: 2026-12-16
- Stream: Coordinator

## Context
None of the 61 legacy words has a Kashmiri-script form; only romanised spellings exist.
The product owner chose to support both Perso-Arabic and Devanagari.

## Decision
- A word has zero or more `writtenForms`, each `{ script, value, verificationStatus }`.
- `script` uses ISO 15924 codes: `Arab` (Perso-Arabic, Kashmiri orthography), `Deva`
  (Devanagari), `Latn` (romanisation). Language tag `ks` (BCP 47: `ks-Arab`, `ks-Deva`, `ks-Latn`).
- `verificationStatus`: `legacy` | `unverified` | `verified`. Only `verified` (and, for the seed,
  `legacy`) forms may be published to learners.
- Seed content ships `Latn` forms with status `legacy`. `Arab`/`Deva` forms are added only by
  a human editor through Studio from a verified source; no automatic transliteration.
- iOS must render RTL `Arab` text correctly (Nastaliq-capable font to be chosen by the iOS
  stream in an ADR) and must hide a script that a word does not have rather than show placeholders.

## Open questions (for the product owner)
- The romanisation convention to verify legacy spellings against.
- Which script a learner sees by default, and whether it is a learner setting.
