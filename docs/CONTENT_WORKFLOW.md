# Content workflow

> Authoritative source: [`MASTER_BUILD_PLAN.md`](MASTER_BUILD_PLAN.md) §5.4, §6. This file has two
> owners (see `PROJECT_ORGANISATION.md` §3): the **Studio** stream writes the editor side below; the
> **Backend** stream adds the server side (validation rules, versioning, manifest generation).

## Editor side (Studio)

Status: words, categories, the dashboard (S2), audio/image uploads (S3), lessons and learning paths
(S4) exist. Validation and publishing (S5) are shown in Studio as "Not yet implemented".

### Golden rule

Studio never generates Kashmiri content: no automatic translation, transliteration, script
conversion or pronunciation. Every written form is typed by a person from a verified source.

### Words

1. **Find before creating.** Search by English, any written form or legacy key. While editing,
   Studio warns about _possible duplicates_ (same written form in the same script, or same English
   translation) with links. This is advisory; the API makes the final decision (409).
2. **Create** a word with at least one translation (BCP 47 language tag, e.g. `en`). New words are
   drafts; nothing reaches learners until a content version is published.
3. **Written forms** (ADR-0004): at most one per script — Perso-Arabic (`Arab`, typed right-to-left
   in a Nastaliq font), Devanagari (`Deva`), Roman (`Latn`). Studio shows a script only if the
   word has it; it never shows placeholders.
4. **Verification** — each written form has a status:
   - `legacy`: shipped in the original app; spelling not yet reviewed.
   - `unverified`: entered or changed in Studio; not yet reviewed.
   - `verified`: confirmed by a reviewer against a verified source.
     Editing the text of a form makes it `unverified` again (reverting to the stored text restores
     its status). **Only Super Admins and Reviewer/Publishers can mark a form verified**, as an explicit
     action ("Mark verified"); Content Editors see the status but not the button. The backend is
     expected to enforce the same rule _(pending product-owner confirmation and Backend B2)_.
5. **Categories** are assigned with checkboxes; notes record source and context for reviewers.
6. **Saving** sends the word's revision as `If-Match`. If someone else saved in the meantime,
   Studio shows a conflict dialog: load the latest version and re-apply your change. Nothing is
   overwritten silently.
7. Audio and images are managed in the word editor (see below). The legacy visual (emoji /
   numeral / colour) is preserved on save.

### Audio and images

- **Pronunciation audio:** MP3 only, up to 5 MB. Only upload recordings of a real speaker from a
  verified source; Studio never generates or converts audio.
- **Images:** PNG, JPEG or WebP, up to 5 MB and 4096 px per side.
- **What happens on upload:** Studio checks the file in your browser (real type from its contents,
  size, dimensions) and computes its SHA-256; the file goes straight to storage with a progress bar;
  the server then verifies size, checksum and type. If anything differs (for example the file was
  altered in transit) the upload is marked _Failed checks_ with the reason and nothing is attached.
- **Replace** uploads a _new version_; the old file is kept and never overwritten.
- **Attach** by saving the word: uploads show "Not saved yet" until you press _Save draft_.
- **Primary image:** choose which image learners see first. **Alt text** is shown but cannot be
  edited yet (needs a contract change).
- The **Assets** page lists every recording and image with status, size, duration or dimensions,
  version, and what it replaces. Filter by kind and status (e.g. _Failed checks_).

### Categories

- Create and edit title, description, theme key (a camelCase id the iOS app understands, e.g.
  `dalLake`) and sort order. Lower sort orders come first.
- **Reorder** with the ↑/↓ buttons. The contract has no bulk reorder, so a move is two updates;
  if the second fails, reload and check the order.
- **Archive** (with confirmation) instead of deleting; archived categories can be restored as
  drafts. Category illustrations are not implemented yet.

### Lessons

- A lesson needs a title and at least one word. Words are taught in the order listed; only existing
  words can be added.
- The **exercise sequence** is played in order. Each step has a type, 1–20 questions, a difficulty,
  2–6 answer choices (only for types that use them) and optionally pictures and/or words.
- **Check before publishing** lists problems that do not block saving a draft: no exercises, words
  without a written form, audio or a picture an exercise needs, too many answer choices.
- **Rewards:** use the active configuration, or pin the lesson to the current one.
- Lessons have no conflict detection yet (contract v0.1): if two people edit one lesson, the last
  save wins.

### Learning paths

- A path is an ordered list of units. Each unit has a title, a category, an optional **map location
  key** (camelCase, agreed with the iOS stream) and its ordered lessons. A lesson can appear once
  per path.
- Nothing is saved until **Save learning paths**, which replaces the whole draft structure. The
  last save wins here too, so agree who is editing.
- Removing a unit does not delete its lessons; Studio warns about lessons that are in no unit.

### Dashboard

Shows only figures returned by `GET /admin/dashboard`. If the API is unavailable, Studio says so
instead of showing numbers.
