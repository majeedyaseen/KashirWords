# Content workflow

> Authoritative source: [`MASTER_BUILD_PLAN.md`](MASTER_BUILD_PLAN.md) §5.4, §6. This file has two
> owners (see `PROJECT_ORGANISATION.md` §3): the **Studio** stream writes the editor side below; the
> **Backend** stream adds the server side (validation rules, versioning, manifest generation).

## Editor side (Studio)

Status: words, categories and the dashboard exist (Studio S2). Assets (S3), lessons and learning
paths (S4), and validation/publishing (S5) are shown in Studio as "Not yet implemented".

### Golden rule

Studio never generates Kashmiri content: no automatic translation, transliteration, script
conversion or pronunciation. Every written form is typed by a person from a verified source.

### Words

1. **Find before creating.** Search by English, any written form or legacy key. While editing,
   Studio warns about *possible duplicates* (same written form in the same script, or same English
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
   expected to enforce the same rule *(pending product-owner confirmation and Backend B2)*.
5. **Categories** are assigned with checkboxes; notes record source and context for reviewers.
6. **Saving** sends the word's revision as `If-Match`. If someone else saved in the meantime,
   Studio shows a conflict dialog: load the latest version and re-apply your change. Nothing is
   overwritten silently.
7. Audio, images and the legacy visual (emoji / numeral / colour) are preserved on save; attaching
   or replacing them arrives with S3.

### Categories

- Create and edit title, description, theme key (a camelCase id the iOS app understands, e.g.
  `dalLake`) and sort order. Lower sort orders come first.
- **Reorder** with the ↑/↓ buttons. The contract has no bulk reorder, so a move is two updates;
  if the second fails, reload and check the order.
- **Archive** (with confirmation) instead of deleting; archived categories can be restored as
  drafts. Category illustrations arrive with S3.

### Dashboard

Shows only figures returned by `GET /admin/dashboard`. If the API is unavailable, Studio says so
instead of showing numbers.
