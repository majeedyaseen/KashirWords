# Backend Implementation Brief — `services/api`

> **Authoritative source of truth:** [`MASTER_BUILD_PLAN.md`](MASTER_BUILD_PLAN.md) (§2, §5, §7, §8, §9, §10, §12).
> Also read: [`PROJECT_ORGANISATION.md`](PROJECT_ORGANISATION.md), [`CONTENT_INVENTORY.md`](CONTENT_INVENTORY.md),
> [`contracts/README.md`](../contracts/README.md), [`DECISIONS/`](DECISIONS/).
> If this brief conflicts with the master plan, the master plan wins — record it in an ADR.

## 1. Product scope

The backend is the **source of truth for published learning content and configuration**, and the
receiver of learner progress. It owns: admin authentication and RBAC, vocabulary, categories,
lessons, learning paths, exercise configuration, asset metadata and upload authorisation,
draft → validate → publish → snapshot → rollback, content manifests, feature/reward/entitlement
configuration, anonymous installation identity, idempotent progress sync and audit logs.

Out of scope: rendering UI, sending executable code or layouts to clients, learner accounts with
personal data (ADR-0005), analytics/advertising.

## 2. Technology stack

| Concern | Choice |
|---|---|
| Language / framework | Swift 6 (language mode 6), Vapor 4 |
| Database | PostgreSQL 16 via Fluent + FluentPostgresDriver; Fluent migrations |
| Object storage | S3-compatible (MinIO locally) via Soto S3; presigned PUT/GET |
| Auth | JWT access tokens (`vapor/jwt`, 15 min) + opaque rotating refresh tokens stored hashed; Bcrypt passwords |
| Validation | Vapor `Validatable` + JSON Schema validation of versioned JSON blobs |
| Logging / metrics | swift-log (JSON in deployed envs), swift-metrics; request IDs |
| Tests | XCTVapor / swift-testing, Postgres test database in Docker |
| Packaging | Docker multi-stage image; `infra/local-development/docker-compose.yml` |
| Contract | `contracts/openapi.yaml` (owner of finalising it) |

Changing any of these requires an ADR with trade-offs (master plan §2).

## 3. Architecture

Modular monolith. Each domain module is a folder with its own models, migrations, DTOs, service
and routes. Modules talk to each other through **service protocols**, never through each other's
Fluent models.

```text
HTTP (routes, DTOs, auth middleware, rate limiting)
   ↓
Domain services (Lexicon, Lessons, Publishing, Assets, Progress, …)   ← business rules, validation
   ↓
Repositories (Fluent) · ObjectStorage protocol (S3 / local adapter) · Clock · IDGenerator
   ↓
PostgreSQL · S3/MinIO
```

Key designs:

- **Draft vs published**: editable tables hold the draft working set. Publishing validates the whole
  draft, writes an immutable `content_publications` row holding the full `ContentPackage` JSON
  snapshot + SHA-256, writes the package and manifest to object storage, and atomically switches the
  active version. Published snapshots are never mutated. Rollback = new version from an old snapshot.
- **Assets** are immutable per version: replacing creates a new asset row with `replacesAssetId`.
  `upload-intents` → client PUTs to presigned URL → `complete` verifies HEAD size, SHA-256 and magic
  bytes (MP3 frame/ID3; PNG/JPEG/WebP signatures). Policy: MP3 ≤ 5 MB; images PNG/JPEG/WebP ≤ 5 MB,
  ≤ 4096 px per side (refine in `docs/CONTENT_WORKFLOW.md`).
- **Progress sync**: `progress_events.event_id` is a primary key / unique constraint; inserts use
  `ON CONFLICT DO NOTHING` so retries return `duplicate`. XP is **derived** from accepted events using
  the reward configuration of the event's content version — never incremented blindly.
- **RBAC**: `superAdmin` (users, roles, everything), `contentEditor` (create/edit drafts, upload
  assets, validate), `publisher` (validate, publish, rollback). Enforced by route-group middleware
  and re-checked in services. Every admin mutation writes an `audit_logs` row (actor, action,
  entity, before/after diff, request ID).
- **Seed import**: idempotent command `swift run App seed --from ../../contracts/seed` that upserts
  the 61 legacy words, 6 categories, 12 lessons and 61 MP3 assets, then publishes version 1.

## 4. Folder structure

```text
services/api/
├── Package.swift
├── Dockerfile
├── README.md
├── Sources/
│   ├── App/
│   │   ├── entrypoint.swift
│   │   ├── configure.swift          # DB, storage, JWT, CORS, middleware, migrations
│   │   ├── routes.swift
│   │   ├── Shared/                  # errors, pagination, request ID, Clock, IDs, JSONSchema
│   │   ├── Modules/
│   │   │   ├── Authentication/  Users/  RolesAndPermissions/
│   │   │   ├── Lexicon/  Categories/  LearningPaths/  Lessons/  Exercises/
│   │   │   ├── Assets/  ContentPublishing/  ContentManifest/
│   │   │   ├── FeatureConfiguration/  RewardConfiguration/  Entitlements/
│   │   │   ├── Installations/  Progress/  Sync/  AuditLog/  Health/
│   │   │   (each: Models/, Migrations/, DTOs/, <Name>Service.swift, <Name>Controller.swift)
│   │   └── Commands/                # seed, create-admin, export-openapi-check
│   └── Run/ (if required by the Vapor template)
├── Migrations/                      # README pointing to per-module Migrations (plan §3 layout)
└── Tests/
    ├── AppTests/                    # per-module tests
    └── ContractTests/               # responses validated against contracts/openapi.yaml + examples
```

Also owned: `infra/docker/`, `infra/local-development/`, `infra/deployment/`, and the
`contracts/seed/` generator script under `scripts/seed/` (headed "Owner: Backend").

## 5. Responsibilities

- Finalise `contracts/openapi.yaml` to v1.0, add `contracts/schemas/` and `contracts/examples/`.
- Write and maintain `docs/DATA_MODEL.md`, `docs/API_CONTRACT.md`, `docs/SECURITY.md`,
  `docs/DEPLOYMENT.md`, server side of `docs/CONTENT_WORKFLOW.md` and `docs/OFFLINE_SYNC.md`.
- Database tables at least as in master plan §5.3, plus `installations` and `asset_versions`
  semantics; UUID PKs, timestamps, FKs, unique constraints (e.g. `(category_id, sort_order)`),
  indexes on lookup/filter columns.
- Generate the canonical seed package (ADR-0003) and prove it matches `CONTENT_INVENTORY.md`.
- Local dev stack that Studio and iOS can run with one command.

## 6. Dependencies

| Needs | From | When |
|---|---|---|
| Nothing to start | — | M0–M2 are independent |
| Studio's editor flows to shape admin endpoints | Studio (cross-stream requests) | M2–M3 |
| iOS feedback on manifest/package shape | iOS (cross-stream requests) | before I-1 |
| External: managed Postgres, object storage, CDN, domain, secrets manager | Product owner | Phase 8 only; use local adapters until then |

## 7. Implementation milestones

Branch per milestone: `backend/<slug>`. Each ends with passing tests and a report.

| ID | Milestone | Exit criteria |
|---|---|---|
| **B0** | `backend/m0-vapor-skeleton`: Vapor app in `services/api`, Swift 6 mode, `/v1/health/live` + `/ready`, docker-compose (Postgres 16 + MinIO + API), `.env` loading, structured logging, CI-ready `swift build`/`swift test` script, README section | `docker compose up` + `curl /v1/health/ready` = 200; tests green |
| **B1** | `backend/m1-data-model-contract`: all core migrations; `docs/DATA_MODEL.md`; contract finalised on `contract/v1-core` with schemas + examples | Migrations run up/down on empty DB; contract branch merged |
| **B2** | `backend/m2-auth-rbac-content`: admin auth (login/refresh rotation/logout/me), `create-admin` command, RBAC middleware, rate limiting on auth, CRUD for words/categories/lessons/learning paths with pagination, filtering, duplicate detection, optimistic concurrency, audit logs; seed generator + `contracts/seed/` | Permission matrix tests per role; seed = 61/6/12/61 with matching checksums. **Checkpoint I-1 (contract v1.0 freeze)** |
| **B3** | `backend/m3-assets-publishing`: storage protocol + S3 adapter + clearly labelled local adapter, upload intents/complete with checksum + magic-byte checks, validation report, publish → snapshot → manifest, version history, rollback, public content endpoints with ETag | Integration test: create word → upload MP3 → add to lesson → validate → publish → manifest lists it. **Checkpoints I-2, I-3** |
| **B4** | `backend/m4-progress-sync`: installations, installation tokens, `/progress/sync` idempotency, reconciliation, reward config endpoints | Retry/duplicate tests never double XP. **Checkpoint I-4** |
| **B5** | `backend/m5-hardening`: CORS to Studio origins, security headers, metrics, error reporting hook, backup/restore + deployment docs, Dockerfile for deploy | `docs/SECURITY.md` & `docs/DEPLOYMENT.md` complete; image builds |

## 8. Testing requirements

From master plan §10 (Backend): authentication and permissions; CRUD; migrations (up and down on
a clean DB); content validation; draft/publish workflow; manifest generation and reproducibility
(same snapshot ⇒ same SHA-256); asset upload authorisation; checksum and MIME validation; version
history and rollback; progress sync idempotency; invalid references; role restrictions.
Plus **contract tests**: every endpoint response validates against `contracts/openapi.yaml`, and
every file in `contracts/examples/` validates against its schema.

Run before each report: `swift build`, `swift test`, migrations on a fresh DB, and a `curl`
smoke script against the running stack. Paste the results in the report.

## 9. Acceptance criteria

- Owns published content/config; stores metadata in PostgreSQL, binaries in object storage only.
- Versioned, documented API matching `contracts/openapi.yaml`.
- Publishing is all-or-nothing; published versions are immutable; rollback creates a new version.
- Permissions enforced server-side and covered by tests for every admin route.
- Retried progress submissions never award XP twice.
- No secrets in Git; local adapters are labelled and never described as production.

## 10. Working independently

- Work only in `services/api/**`, `infra/**`, `scripts/seed/**`, your docs, and `contracts/**`
  via `contract/*` branches. Do not touch the iOS app or `apps/studio`.
- You own the Docker stack. Tell other streams in your report how to start it and which seed
  admin credentials *mechanism* exists (a command — never commit real credentials).
- Do not invent Kashmiri content. The seed comes only from the legacy files listed in
  `CONTENT_INVENTORY.md`; read them, do not move or modify them.

## 11. Integration requirements

- Studio consumes `/v1/auth/*` and `/v1/admin/*`; iOS consumes `/v1/content/*`, `/v1/config/*`,
  `/v1/installations`, `/v1/progress*`.
- CORS: only `CORS_ALLOWED_ORIGINS` (Studio). iOS needs no CORS.
- Asset `deliveryUrl`s are never identities; clients key on asset ID + SHA-256.
- Announce every contract change in your report with the merged `contract/*` branch name.
