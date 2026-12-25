# API Contract — conventions

Owner: Backend stream. Companion to [`contracts/openapi.yaml`](../contracts/openapi.yaml)
(**1.0.0-rc.3**). The OpenAPI file is the only definition of endpoints and shapes; this document
explains the rules that a schema cannot express. Decisions are recorded in ADR-0009.

## 1. Basics

- Base URL `/v1`. Local: `http://localhost:8080/v1`. No production URL exists yet.
- JSON only (`application/json; charset=utf-8`), `camelCase` fields, ISO-8601 UTC timestamps
  with `Z`, UUID identifiers, ISO 15924 scripts, BCP 47 language tags.
- Optional fields may be omitted or `null`; clients must accept both. Servers always send
  every field marked required.
- Unknown fields must be ignored by clients. Unknown enum values in content (for example a new
  `ExerciseType`) must be skipped and reported, never crash.

## 2. Versioning

- `info.version` is semver. Breaking change → major bump + ADR; additive optional field or new
  endpoint → minor bump. Until checkpoint I-1 the contract is `1.0.0-rc.N`.
- Content: `ContentPackage.schemaVersion` / `ContentManifest.schemaVersion` = 1. A client whose
  supported schema version is below `minimumClientSchemaVersion` keeps its last valid package.
- Versioned blobs: `ExerciseStep.config` is validated against
  `contracts/schemas/exercise-<type>.schema.json`; `ProgressEvent.payload` against
  `contracts/schemas/progress-<type>.v<payloadVersion>.schema.json`.

## 3. Authentication and authorisation

| Caller | How | Token |
|---|---|---|
| Studio admin | `POST /auth/login` (email + password) | JWT access token (15 min) + opaque refresh token (14 days) |
| iOS installation | `POST /installations` (anonymous, ADR-0005) | JWT access token (`scope: progress`) + opaque refresh token |
| Learner content | none | public `/content/*`, `/config/*` |

- Send `Authorization: Bearer <accessToken>`. Refresh before `accessTokenExpiresAt`.
- Access-token claims: `sub` (user or installation id), `typ` (`admin` | `installation`), `sid`
  (refresh-token family id), `roles` (admin only), `scope`, `iat`, `exp`, `iss`, `aud`.
- Refresh tokens are single use. `POST /auth/refresh` returns a new pair and revokes the old
  token. Presenting an already-used token revokes the entire family (`401 refresh_token_reused`).
- `POST /auth/logout` revokes the family of the given `refreshToken`, or, without a body, the
  family named by the access token's `sid`. Always `204`, even if already revoked.
- Changing a password revokes the user's other families; deactivating a user revokes all.
- `POST /installations` with an already-registered `installationId` returns `409 conflict`; the
  device keeps using its stored tokens. A device without tokens (the first answer was lost)
  registers again with a new `installationId`.
- Installation refresh tokens last 400 days, renewed by every refresh, so a long break does not lock
  a device out. If the answer to a refresh is lost, an installation may present the same token again:
  it is refused as reused only once its replacement has been used.

### Role matrix (enforced server-side; Studio only mirrors it)

| Operation | contentEditor | publisher | superAdmin |
|---|---|---|---|
| Read admin content, assets, dashboard | ✔ | ✔ | ✔ |
| Create / edit / archive draft words, categories, lessons, learning paths | ✔ | ✔ | ✔ |
| Set a written form to `verified` | — | ✔ | ✔ |
| Upload / complete assets, edit alt text | ✔ | ✔ | ✔ |
| Validate draft | ✔ | ✔ | ✔ |
| Publish, roll back | — | ✔ | ✔ |
| Read audit log | — | ✔ | ✔ |
| Manage admin users | — | — | ✔ |

`publisher` is the master plan's "Reviewer / Publisher" role; verifying a written form is a
review action, so it belongs there (Studio cross-stream request 7).

## 4. Errors

Every non-2xx response (except `304`, and `422` from publish, which returns a
`ValidationReport`) has the `Error` body `{code, message, details?, requestId?}`. `requestId`
equals the `X-Request-ID` response header. Clients branch on `code`, never on `message`.

| HTTP | `code` | When |
|---|---|---|
| 400 | `bad_request` | Malformed JSON or parameters |
| 401 | `unauthorized` | Missing/invalid/expired access token |
| 401 | `invalid_credentials` | Wrong email or password (never says which) |
| 401 | `refresh_token_reused` / `refresh_token_invalid` | See §3 |
| 403 | `forbidden` | Authenticated but the role does not allow it |
| 404 | `not_found` | Unknown id or version |
| 409 | `conflict` | Unique constraint (e.g. email, installation id) or state conflict |
| 409 | `duplicate_word` | A written form (same script, case-insensitive, trimmed) already exists |
| 409 | `draft_changed` | `expectedDraftRevision` is stale |
| 412 | `precondition_failed` | `If-Match` does not match the current revision |
| 413 | `payload_too_large` | Body over the limit (1 MB; sync: 500 events) |
| 422 | `validation_failed` | Body is well-formed but invalid; `details[]` lists issues |
| 428 | `precondition_required` | `If-Match` missing where required |
| 429 | `rate_limited` | With `Retry-After` |
| 500 | `internal_error` | Unexpected; details only in server logs |
| 503 | `not_ready` / `unavailable` | Dependency down |

`details[].field` uses bracket notation relative to the request body, e.g.
`translations[0].value` (Studio request 8).

## 5. Pagination

Cursor pagination on list endpoints that can grow (`/content/lexicon`, `/admin/words`,
`/admin/assets`, `/admin/users`, `/admin/audit-log`): `?limit=` (1–200, default 50) and
`?cursor=` copied verbatim from the previous page's `nextCursor`. `nextCursor: null` means the
last page. Cursors are opaque and may expire; an invalid cursor returns `400 bad_request`.
Small, bounded collections (categories, lessons, learning paths, publications) return arrays.

## 6. Concurrency and caching

- Editable entities (`Word`, `Category`, `Lesson`, `LearningPath`, `AdminUser`) have a
  `revision` that increases by 1 on every change. Responses carry `ETag: "<revision>"`.
  `PATCH`/`PUT` require `If-Match` with that value (428 if missing, 412 if stale).
- `PATCH` endpoints take the full `*Input` object (replace semantics); omitted optional fields
  are cleared.
- Omitting `status` in an input makes the item a `draft`; an item that is already `archived` stays
  archived until `status: "draft"` is sent.
- The whole draft has a `draftRevision` that increases on every draft change; publish with
  `expectedDraftRevision` to avoid publishing changes you have not validated.
- Public content and configuration: `ETag` = SHA-256 of the body; send `If-None-Match` for `304`.
  They all come from the active version and answer `404 not_found` until something is published.
  `/content/versions/{version}` is immutable (`Cache-Control: public, max-age=31536000, immutable`).

## 7. Content lifecycle

- `status`: `draft` (new or changed since the active publication) → `published` (identical to the
  active publication) or `archived` (excluded from the next publication). Editors set only
  `draft` or `archived`; publishing sets `published`.
- Publishing validates the whole draft, writes an immutable snapshot and manifest, and activates
  it atomically. Published versions never change. Rollback publishes an old snapshot as a new
  version (`rolledBackFromVersion`).
- Learners only receive written forms with `verificationStatus` `legacy` or `verified`.
- Validation reports every problem of the draft at once. Items a learner can reach from a learning
  path must be complete, otherwise the issue is an `error` and nothing is published:
  a word needs an English translation, a `legacy` or `verified` form and a `ready` recording; a
  lesson needs exercises, each with at least two usable words; and nothing may refer to an archived
  item. An incomplete word or lesson that is in no learning path is a `warning`: it is left out and
  stays a `draft`.
- In a package every item is `published`. Editor-only data is removed: `Word.notes` and
  `Asset.originalFilename` are `null`. `Asset.deliveryUrl` is `null` too: locations are in the
  manifest, so the package does not depend on where files are hosted.
- The first `rewardConfigurations` entry is the default one.
- After publishing or rolling back, an item is `published` if learners now get exactly its draft
  content, otherwise `draft`. This changes neither its `revision` nor the `draftRevision`. Rolling
  back does not change the draft: fix it before publishing again.
- `legacy` marks spellings imported from the released app. It is accepted only for a form that
  already has it, with the same value; otherwise `422`. New or changed text starts as `unverified`.
- Sending back an unchanged `verified` form is allowed for every editing role; setting it, or
  changing its value while keeping `verified`, needs publisher or superAdmin (`403` otherwise).
- A word or category may only start using an asset that is `ready`; one it already
  uses may stay whatever its status.
- A lesson belongs to at most one learning path and appears in it once.

## 8. Assets

- Upload: `POST /admin/assets/upload-intents` → `PUT` the bytes to `uploadUrl` with exactly
  `uploadHeaders` before `expiresAt` → `POST /admin/assets/{id}/complete`. The server verifies
  size, SHA-256 and magic bytes and sets `ready` or `failed` with `failureReasons`
  (`object_missing`, `size_mismatch`, `checksum_mismatch`, `mime_mismatch`, `unreadable_audio`,
  `unreadable_image`, `dimensions_too_large`).
- Completing a `ready` asset again returns it unchanged, so a retry is safe. A `failed` asset stays
  failed (`409`): start a new upload.
- Policy: `audio/mpeg` ≤ 5 MiB; `image/png|jpeg|webp` ≤ 5 MiB and ≤ 4096 px per side.
- Assets are immutable. Replacing creates a new asset with `replacesAssetId` and `version + 1`.
- `deliveryUrl` / manifest `url` are locations, never identities: key caches on asset `id` +
  `sha256`.

## 9. Progress sync

- **Idempotent by `eventId`.** A repeat from the same installation → `duplicate`; an `eventId` used
  by another installation → `rejected` (`event_id_conflict`).
- **Results.** Up to 500 events or 1 MB per request (`413` above). Each gets its own result, in
  request order; the request succeeds as a whole even when some are rejected. `422` only when
  `events` or an `eventId` is unusable.
- **After a result, remove the event from the queue**, whatever its status. After a timeout, `429`
  or `5xx` send the same events again, unchanged. Rejected events are not stored.
- **Order.** Events of one request are applied in `occurredAt` order. Send older events first.
- **XP is derived by the server**, never taken from the client, with the reward configuration of the
  event's `contentVersion` (0 = bundled seed): the lesson's `rewardConfigurationId`, else the default.
  - `lessonCompleted`: `round(xpPerCorrect × correctCount × s)`, plus `round(perfectLessonBonus × s)`
    when there was at least one question and every answer was correct. `s` is `replayXpScale` when the
    lesson was completed before, else 1. Halves round up.
  - `reviewCompleted`: `reviewBonus`. `legacyProgressImported`: `totalXp` as reported, because the V2
    app had no event history. Other events earn 0.
- **Once only**, also under a new `eventId`: `lessonCompleted` per `lessonAttemptId`,
  `reviewCompleted` per `reviewSessionId`, `achievementUnlocked` per key and `dailyGoalMet` per
  `localDate` (else `already_recorded`); `legacyProgressImported` per installation (else
  `already_imported`). Any well-formed achievement key is accepted.
- **Streak.** Counts local days with a finished lesson; one rest day in between keeps it, a longer
  break starts again at 1. Daily goals do not affect it, because a learner may have none. The server
  returns 0 once the streak is over in every time zone; for the exact local moment, compare
  `lastActiveDate` with today.
- **Other rejections:** `occurredAt` more than 24 h in the future (`occurred_in_future`); a `lessonId`
  that the `contentVersion` does not contain (`unknown_lesson`); an unusable envelope
  (`invalid_event`) or payload (`invalid_payload`), including `correctCount` above `questionCount`.
- No personal data is accepted: no names, nicknames, avatars, emails or device identifiers.

## 10. Rate limits

Defaults (tunable per environment): `/auth/login` 5/min per email+IP and 20/min per IP;
`/auth/refresh` 30/min per family; `/installations` 10/hour per IP; `/progress/sync` 60/min per
installation. Exceeding returns `429 rate_limited` with `Retry-After`.

## 11. Changelog

| Version | Change |
|---|---|
| 0.1.0-draft | Phase 0 draft |
| 1.0.0-rc.1 | Backend B1: named body schemas; health bodies; `/auth/password`; logout body; admin users; word duplicates endpoint and `status` on inputs; category `revision`/`If-Match`/reorder; lesson and learning-path `revision`/`If-Match`/GET by id; learning paths edited per path (`PUT /admin/learning-paths/{id}`) instead of a whole-array `PUT`; asset pagination, GET/PATCH by id; typed feature/reward/entitlement config; audit entries; `legacyProgressImported`; `ProgressSnapshot.achievementIds` → `achievementKeys`; `TokenPair.refreshTokenExpiresAt`; schemas and examples |
| 1.0.0-rc.1 (clarified) | Backend B2: seed package in `contracts/seed/`; rules for an omitted `status`, `legacy` and `verified` forms, asset references and lesson placement written down. No schema changes |
| 1.0.0-rc.2 | Backend B3: `Publication.publishedBy` may be `null` (published by the seed command); `ETag`/`304`/`404` on every public content and config endpoint; publishing rules, package contents and upload failure codes written down |
| 1.0.0-rc.3 | Backend B4: progress rules written down in full. `lessonCompleted` payload: optional `localDate`, `questionCount` may be 0, once per `lessonAttemptId`; `reviewCompleted` once per `reviewSessionId`; reasons `invalid_event` and `already_recorded`; `ProgressSnapshot.lastActiveDate`; streaks count days with a finished lesson instead of days the goal was met; installation refresh tokens last 400 days and survive a lost answer |
