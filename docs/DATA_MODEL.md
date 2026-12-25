# Data Model

Owner: Backend stream. PostgreSQL 16 schema created by the Fluent migrations in
`services/api/Sources/App/**/Migrations/` (registered in order in `AppMigrations.all`,
`Sources/App/configure.swift`). The SQL in those files is the precise definition; this document
explains it. API shapes are in `contracts/openapi.yaml`; conventions in `docs/API_CONTRACT.md`.

Status: **B1** — every table exists with keys, constraints and indexes. Services, Fluent models
and endpoints arrive in B2–B4 (B2: identity, lexicon, learning content, audit log; B3: assets, publishing; B4: installations, progress).

## 1. Principles

- **Identifiers:** UUID primary keys (`gen_random_uuid()` by default). Seed rows use the
  deterministic UUIDv5 IDs of ADR-0003/ADR-0009, with the legacy slug kept in `legacy_key`
  (unique, read-only). The spelling of a word is never an identifier.
- **Timestamps:** `timestamptz`, UTC. `created_at`/`updated_at` on editable rows;
  `updated_at` is maintained by the `kw_set_updated_at()` trigger.
- **Enumerations:** `text` + `CHECK` constraints (not PostgreSQL enum types), so adding a value is
  a one-line migration. Exercise types are free text matching `^[a-zA-Z]{1,64}$`; the service
  accepts only the contract's `ExerciseType` values on input, but stored rows survive new types.
- **Binaries never in the database:** assets store metadata and an `object_key`; bytes live in
  S3-compatible storage (ADR-0008 locally).
- **Draft vs published:** editable tables hold the draft working set. Publishing writes an
  immutable JSON snapshot to `content_versions`; clients only ever read snapshots.
- **Invariants in the database, not only in code:** uniqueness, ownership, immutability and
  once-only progress rules are constraints or triggers, so a service bug cannot break them.
- **No personal data about learners:** installations are anonymous (ADR-0005). The only personal
  data stored is admin users' email and display name.

## 2. Entity overview

```text
users ─< user_roles >─ roles                    installations ─< refresh_tokens >─ users
                                                     │
assets ◄─ words.audio_asset_id                       ├─< progress_events
  ▲  ▲      │                                        ├── installation_progress
  │  │      ├─< word_written_forms                   ├─< lesson_progress
  │  │      ├─< word_translations                    └─< installation_achievements
  │  └──────┼─< word_image_assets (primary image FK back from words)
  │         └─< word_category_assignments >─ categories ◄── learning_path_units >── learning_paths
  │                                              ▲                │
  └── lesson_asset_assignments >─ lessons ───────┘  lessons.unit_id ┘
                                    ├─< lesson_words >─ words
                                    ├─< exercises >─ exercise_configurations
                                    └── reward_configurations

feature_configurations   entitlement_configurations ─< entitlement_products   achievements
content_draft_state (1 row)   content_versions ─< content_publications   audit_logs
```

## 3. Tables by module

### Foundation (`M001_Foundation`)

| Object | Purpose |
|---|---|
| `pg_trgm` extension | Trigram GIN indexes for `q` substring search |
| `kw_set_updated_at()` | `BEFORE UPDATE` trigger function setting `updated_at` |
| `kw_forbid_mutation()` | Raises `restrict_violation` (23001); used by append-only/immutable tables |
| `kw_bump_draft_revision()` | Statement-level trigger function: `content_draft_state.revision += 1` |
| `content_draft_state` | Exactly one row (`id = 1`); `revision` = `draftRevision` in the contract |

Every draft table (§ Lexicon, Learning content, Configuration, reward configurations) has an
`AFTER INSERT OR UPDATE OR DELETE … FOR EACH STATEMENT` trigger that bumps the draft revision.
`PublishRequest.expectedDraftRevision` compares against it.

### Users, roles, installations, tokens (`M002_Identity`)

| Table | Key columns and rules |
|---|---|
| `users` | Admin (Studio) accounts. `email` unique case-insensitively (`lower(email)` index); `password_hash` (Bcrypt, B2); `is_active`; `revision` (If-Match); `last_login_at`, `password_changed_at` |
| `roles` | Reference rows inserted by the migration: `superAdmin`, `contentEditor`, `publisher` |
| `user_roles` | PK `(user_id, role_id)`; `granted_by` |
| `installations` | Anonymous app installations (ADR-0005). PK is the device-generated UUIDv4; `platform` = `ios`; `app_version`; `last_seen_at`; `revoked_at` |
| `refresh_tokens` | Opaque tokens stored **hashed** (`token_hash` unique). `family_id` groups a rotation chain; `used_at`, `replaced_by_id` record rotation; `revoked_reason` ∈ rotated, reused, logout, passwordChanged, userDeactivated, admin. Exactly one of `user_id` / `installation_id` (CHECK `num_nonnulls = 1`) |

### Assets (`M003_Assets`)

`assets`: `kind` (audio/image) must agree with `mime_type` (audio/mpeg; image/png|jpeg|webp);
`byte_size` 1 – 5 MiB; `sha256` 64 lowercase hex; `object_key` unique; images ≤ 4096 px per side;
`status` ∈ pendingUpload, processing, ready, failed, archived (`ready` requires `verified_at`);
`failure_reasons text[]`. **Immutable binaries:** a replacement is a new row with
`replaces_asset_id` and `version > 1` (CHECK: `replaces_asset_id IS NULL ⇔ version = 1`).
`legacy_key` holds the legacy audio path for seed assets. Unverified bytes are at `uploads/<id>` in
storage; `object_key` (`assets/<id>/v<version>.<ext>`) is written once, after verification.

### Lexicon (`M004_Lexicon`)

| Table | Key columns and rules |
|---|---|
| `categories` | `title`, `description`, `theme_key`, `illustration_asset_id`, `sort_order` **unique, deferrable** (reorders swap positions in one transaction), `status`, `revision` |
| `words` | `status`, `notes`, legacy `visual_kind`/`visual_value` (both or neither), `audio_asset_id`, `primary_image_asset_id`, `revision`, `schema_version = 1` |
| `word_written_forms` | ADR-0004. One per `(word_id, script)`; `script` ∈ Arab, Deva, Latn; `value` trimmed, 1–200 chars; generated `normalized_value = lower(value)`; `verification_status` ∈ legacy, unverified, verified (`verified` requires `verified_at`; who may set it is enforced by the service, ADR-0009). Indexes: `(script, normalized_value)` for duplicate detection (409 `duplicate_word`) and trigram GIN for search |
| `word_translations` | `language` (BCP 47), `value`, generated `normalized_value`; unique `(word_id, language, normalized_value)`; ordered by deferrable unique `(word_id, sort_order)`; trigram GIN |
| `word_category_assignments` | PK `(word_id, category_id)`; deleting a category with words is refused (RESTRICT) |
| `word_image_assets` | PK `(word_id, asset_id)`, ordered. `words(id, primary_image_asset_id)` has a **deferred composite FK** into this table: the primary image must be one of the word's images, checked at commit |

### Reward configuration (`M005_RewardConfiguration`)

`reward_configurations`: the contract's `RewardConfiguration` fields as columns
(`star_thresholds jsonb` array, `daily_goal_options int[]`, legacy `quick_challenge_seconds`,
`explorer_word_count`, `lesson_milestone`); `key` unique; at most one `is_default` (partial unique
index). Lessons with `reward_configuration_id = NULL` use the default.

### Learning content (`M006_LearningContent`)

| Table | Key columns and rules |
|---|---|
| `learning_paths` | `title`, `status`, `revision` (contract `LearningPath`, legacy course) |
| `learning_path_units` | `learning_path_id` (cascade), `category_id`, `location_key`, `sort_order` deferrable-unique per path |
| `lessons` | `title`, `category_id`, placement `unit_id` + `unit_sort_order` (both or neither; deferrable-unique per unit), `reward_configuration_id`, `entitlement` ∈ free/plus, `status`, `revision` |
| `lesson_words` | PK `(lesson_id, word_id)`, ordered (deferrable-unique `sort_order`); a word used by a lesson cannot be deleted |
| `exercise_configurations` | Immutable (UPDATE forbidden), content-addressed JSON blobs: unique `(exercise_type, schema_version, config_sha256)`; validated against `contracts/schemas/exercise-<type>.schema.json` |
| `exercises` | One `ExerciseStep` of a lesson's `exerciseSequence`: `sort_order`, `exercise_type`, `question_count` 1–20, `difficulty`, `answer_choice_count` 2–6, `modes ⊆ {pictures, words}`, `configuration_id` |
| `lesson_asset_assignments` | Lesson cover/illustration assets |

### Configuration (`M007_Configuration`)

`feature_configurations` (`key` → `enabled`; contract `FeatureFlags`),
`entitlement_configurations` (`free`, `plus`) and `entitlement_products` (App Store
`product_id` unique, `display_name`). Subscriptions stay disabled by flag until the child-privacy
review (master plan §9).

### Content publishing (`M008_ContentPublishing`)

| Table | Key columns and rules |
|---|---|
| `content_versions` | **Immutable** (UPDATE/DELETE forbidden by trigger). PK `version`; `source` ∈ publish, rollback, seed; full `package` and `manifest` JSON with their SHA-256 and object keys; `draft_revision` it was built from; `rolled_back_from_version` (required iff `source = rollback`, and older); `created_by` (no FK, so user deletion cannot touch it) |
| `content_publications` | One per version: `published_by`, `notes`, `is_active` (**at most one active**: partial unique index), `activated_at`/`deactivated_at`. Activating a version = one transaction that deactivates the old row and activates the new one |

`jsonb` does not keep key order, so the served bytes are rebuilt as canonical JSON (sorted keys) and
compared with the stored SHA-256 before use.

`M012_PublishingStatus`: a transaction that sets `kw.publishing` can change `status` without
touching `updated_at` or the draft revision. Only publishing uses it.

### Achievements (`M009_Achievements`)

`achievements`: stable `key` (contract `achievementKeys`), `title`, `description`, versioned
`criteria jsonb`, `xp_reward`, `sort_order`, `status`. No achievements are seeded: the legacy
content defines none.

### Progress (`M010_Progress`)

| Table | Key columns and rules |
|---|---|
| `progress_events` | Source of truth for learner progress. PK `event_id` (**idempotency**: `INSERT … ON CONFLICT (event_id) DO NOTHING`); `installation_id` (cascade delete); `type`; `payload_version`; `content_version` (0 = bundled seed); `lesson_id`/`word_id` without FKs (published IDs outlive draft rows); `payload jsonb`; `status` accepted/rejected with `reject_reason`; `xp_awarded` (0 unless accepted). UPDATE forbidden. **Once-only rules as partial unique indexes** on accepted events: one `legacyProgressImported` per installation, one `achievementUnlocked` per `(installation, achievementKey)`, one `dailyGoalMet` per `(installation, localDate)` |
| `installation_progress` | Derived: `total_xp`, `current_streak_days`, `last_active_date` (latest local day with a finished lesson), `last_event_received_at`. Locked during a sync |
| `lesson_progress` | Derived, PK `(installation_id, lesson_id)`: `best_stars`, `best_accuracy`, `completed_count`, `xp_earned`, first/last completion |
| `installation_achievements` | Derived, PK `(installation_id, achievement_key)`, linked to the unlocking event |

`M013_ProgressSync` renames `last_goal_date` to `last_active_date`, adds `progress_events.local_date`
(required for an accepted `lessonCompleted`) and adds two once-only indexes: `lessonCompleted` per
`lessonAttemptId` and `reviewCompleted` per `reviewSessionId`. Rejected events are not stored;
`status` and `reject_reason` stay in the table but only `accepted` is written.

The master plan's `user_progress` / `user_achievements` are realised as `installation_progress`,
`lesson_progress` and `installation_achievements`, because v1 learners are installations, not
users (ADR-0005). Derived tables can be rebuilt from accepted events.

### Audit log (`M011_AuditLog`)

`audit_logs`: **append-only** (UPDATE/DELETE forbidden). `actor_type` ∈ user, system, command;
`actor_user_id` (no FK, so history is never rewritten) plus an `actor_email` snapshot (required
for users); `action` as `entity.verb`; `entity_type` (contract `AuditEntityType`), `entity_id`;
`before`/`after` JSON; `request_id` (the `X-Request-ID`). Indexed by time, by entity and by actor.

## 4. Mapping to the master plan (§5.3)

| Master plan table | Realised as |
|---|---|
| users, roles, user_roles | same |
| refresh_tokens or sessions | `refresh_tokens` (families = sessions) |
| words, word_translations | `words`, `word_translations`, plus `word_written_forms` (ADR-0004) and `word_image_assets` |
| categories, word_category_assignments | same |
| learning_paths, learning_path_units, lessons, lesson_words | same |
| exercises, exercise_configurations | same (steps + immutable config blobs) |
| assets, lesson_asset_assignments | same |
| content_versions, content_publications | same (immutable snapshots + publication records) |
| feature_configurations, reward_configurations | same, plus `entitlement_configurations` / `entitlement_products` |
| achievements | same |
| user_progress, user_achievements | `installation_progress`, `lesson_progress`, `installation_achievements` |
| progress_events, audit_logs | same |
| — | `installations`, `content_draft_state` |

## 5. Migrations

```bash
cd services/api
swift run App migrate --yes            # apply all pending
swift run App migrate --revert --yes   # revert the last batch
```

Each migration runs in one transaction. Released migrations are never edited or reordered; a
schema change is a new migration appended to `AppMigrations.all`. Tests prove, on a fresh
database: up creates exactly the documented tables; down removes everything (tables, functions,
extension); each migration's `down` is complete on its own; up works again after down.

## 6. Retention and deletion (see docs/SECURITY.md, "Data kept")

- Deleting an installation cascades to its tokens, events and derived progress.
- The `cleanup` command deletes expired refresh tokens, and used ones after 30 days. An installation's used
  token stays while its replacement is unused.
- How long learner data is kept is not decided yet.
- Published snapshots and the audit log are kept indefinitely (immutable by design).
