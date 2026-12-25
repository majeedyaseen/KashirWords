# ADR-0017: Uploads, publishing and rollback
- Status: Proposed
- Date: 2026-12-25
- Stream: Backend

## Context
Backend B3 adds uploads and publishing. The master plan (§5.4–5.5) asks for verified files, an
immutable snapshot, all-or-nothing publishing and rollback under a new version. It leaves open what
exactly blocks a publication, how files stay immutable, and what happens to the draft.

## Decision
1. **Verified files are copied.** Browsers upload to `uploads/<id>`; after verification the API
   writes `assets/<id>/v<n>.<ext>`. An upload URL that is still valid can never change a checked file.
2. **Published files are public by address**, through a CDN or the bucket. `uploads/` is private and
   listing is off. Signed download URLs would expire inside offline packages and defeat caching.
3. **Reachable content must be complete; other work is left out.** A problem in anything a learner can
   open from a learning path blocks publishing. An unfinished word or lesson in no path is only a
   warning, so one editor's half-written word does not stop everyone.
4. **Snapshot in PostgreSQL, copy in storage.** PostgreSQL is the source of truth. Storage keys
   contain the SHA-256, so a failed attempt can never be mistaken for a published file.
5. **Packages have no file locations or editor-only data.** Locations are in the manifest. The same
   draft, version and time give the same bytes.
6. **Rollback leaves the draft alone.** The old snapshot becomes a new version, and items that differ
   from it show as `draft`. Overwriting the draft would destroy work.
7. **Publishing is not an edit.** It changes `status` only, not `revision` or the draft revision, so
   open editors do not get conflicts.
8. **The seed command publishes version 1** when nothing is published, without a user:
   `Publication.publishedBy` is `null` (contract 1.0.0-rc.2).
9. **A storage mock** (`STORAGE_DRIVER=local-mock`) serves tests and runs without Docker. Production
   refuses it.

## Consequences
- After a rollback, publishing again brings the rolled-back changes back unless the draft is fixed.
- Manifest URLs are fixed when publishing. After moving to another CDN address, publish once more.
- Each upload passes through the API once (at most 5 MiB) to be checked.
- A verified file can be downloaded before it is published by someone who knows its random address.

## Alternatives considered
- Blocking on every draft problem: simple, but any unfinished word would stop all publishing.
- Resetting the draft on rollback: matches what learners see, but loses edits.
- Serving packages only from the API: one place less, but no CDN and more load on the API.
