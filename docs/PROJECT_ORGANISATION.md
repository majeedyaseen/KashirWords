# Kashir Words — Project Organisation

> Authoritative source of truth: [`MASTER_BUILD_PLAN.md`](MASTER_BUILD_PLAN.md).
> This document explains how the three products are organised so that three Claude Code
> sessions can build them in parallel without architectural or Git conflicts.
> If this document and the master plan disagree, the master plan wins; record the
> conflict in `docs/DECISIONS/` and fix this document.

Status: Phase 0 (organisation). No application has been re-implemented yet.

---

## 1. Analysis of the master plan

The master plan describes **one product platform with three deliverables**:

| Product | Purpose | Talks to |
|---|---|---|
| **iOS app** (`apps/ios`) | Offline-first learning game for children | Backend public content + progress APIs |
| **Backend** (`services/api`) | Source of truth for content, assets, publishing, progress | PostgreSQL, S3-compatible storage |
| **Studio** (`apps/studio`) | Internal CMS for editors/reviewers/publishers | Backend admin APIs only |

The three products **never share code**. They share only:

1. **Contracts** — `contracts/openapi.yaml`, JSON schemas, example payloads and seed data.
2. **Documentation** — `docs/`.
3. **Local infrastructure** — `infra/local-development` (Docker Compose for Postgres + MinIO + API).

Key risks the organisation must defend against:

| Risk | Mitigation |
|---|---|
| Three sessions define incompatible models | Contract-first: one OpenAPI file + fixtures, changed only through the contract process (§5) |
| iOS move into `apps/ios` breaks the Xcode project or loses content | Move is iOS milestone M0 only, done with `git mv`, verified by build + content-inventory test |
| Seed content gets different IDs in backend vs iOS | Deterministic UUIDv5 IDs from legacy slugs (ADR-0003) |
| Kashmiri text or audio is invented | Content can only come from the existing 61 entries or from a human editor through Studio |
| Two sessions edit the same file | File ownership table (§3) + one worktree per session (§6) |
| Studio is built against a backend that does not exist yet | Studio develops against a contract-generated mock, clearly labelled, then switches to the real API |

---

## 2. Monorepo structure

The monorepo lives in the existing repository (`github.com/majeedyaseen/KashirWords`), on the
integration branch **`BUILDING_WITH_CLAUDE`**, cut from `V2_Attempt` (`e4c14ed`). History is kept.

Target layout (✅ exists now, ⏳ created by the owning stream):

```text
KashirWords/                       (repo root)
├── CLAUDE.md                      ✅ shared rules every session loads
├── README.md                      ✅ how to run all three products (updated per phase)
├── .gitignore                     ✅
├── .env.example                   ✅ documented variables, no secrets
├── apps/
│   ├── ios/                       ⏳ iOS M0: git mv of KashirWords/, KashirWords.xcodeproj, *Tests
│   │   ├── KashirWords.xcodeproj
│   │   ├── KashirWords/
│   │   ├── KashirWordsTests/
│   │   ├── KashirWordsUITests/
│   │   └── README.md
│   └── studio/                    ⏳ Studio M0
│       ├── app/  components/  features/  lib/  tests/
│       └── README.md
├── services/
│   └── api/                       ⏳ Backend M0
│       ├── Package.swift
│       ├── Sources/  Tests/
│       └── README.md
├── contracts/                     ✅ shared agreement (see contracts/README.md)
│   ├── openapi.yaml               ✅ v0.1 DRAFT
│   ├── schemas/                   ⏳ JSON Schemas for versioned JSON (exercise config, events)
│   ├── examples/                  ⏳ canonical example payloads used by all test suites
│   └── seed/                      ⏳ canonical seed package exported from the 61 legacy words
├── docs/
│   ├── MASTER_BUILD_PLAN.md       ✅ authoritative plan (copied from the original)
│   ├── PROJECT_ORGANISATION.md    ✅ this file
│   ├── CONTENT_INVENTORY.md       ✅ audit of existing words, audio, lessons
│   ├── IOS_IMPLEMENTATION.md      ✅ brief
│   ├── BACKEND_IMPLEMENTATION.md  ✅ brief
│   ├── STUDIO_IMPLEMENTATION.md   ✅ brief
│   ├── LAUNCHING_SESSIONS.md      ✅ how to start the three sessions
│   ├── prompts/                   ✅ session starter prompts
│   ├── DECISIONS/                 ✅ ADRs
│   ├── DATA_MODEL.md              ⏳ backend
│   ├── API_CONTRACT.md            ⏳ backend (prose companion to openapi.yaml)
│   ├── CONTENT_WORKFLOW.md        ⏳ backend + studio
│   ├── OFFLINE_SYNC.md            ⏳ iOS + backend
│   ├── SECURITY.md                ⏳ backend
│   ├── DEPLOYMENT.md              ⏳ backend
│   └── DESIGN_SYSTEM.md           ⏳ iOS (Studio adds its own section)
├── infra/
│   ├── docker/                    ⏳ backend
│   ├── local-development/         ⏳ backend (docker-compose: postgres, minio, api)
│   └── deployment/                ⏳ backend
└── scripts/                       ⏳ shared helper scripts (each script names its owner)
```

Until iOS M0 lands, the app still lives at the repository root (`KashirWords/`,
`KashirWords.xcodeproj`, `KashirWordsTests/`, `KashirWordsUITests/`). Only the iOS session
may touch those paths.

---

## 3. Ownership boundaries

| Path | Owner | Others may… |
|---|---|---|
| `apps/ios/**` and, before M0, `KashirWords*/**` at root | **iOS** | read only |
| `services/api/**` | **Backend** | read only |
| `infra/**` | **Backend** | read; Studio/iOS may request changes |
| `apps/studio/**` | **Studio** | read only |
| `contracts/**` | **Shared — contract process (§5)** | propose via a `contract/*` branch |
| `docs/IOS_IMPLEMENTATION.md`, `docs/OFFLINE_SYNC.md` (client side), `docs/DESIGN_SYSTEM.md` | iOS | read |
| `docs/BACKEND_IMPLEMENTATION.md`, `docs/DATA_MODEL.md`, `docs/API_CONTRACT.md`, `docs/SECURITY.md`, `docs/DEPLOYMENT.md` | Backend | read |
| `docs/STUDIO_IMPLEMENTATION.md`, `docs/CONTENT_WORKFLOW.md` (editor side) | Studio | read |
| `docs/DECISIONS/ADR-*.md` | Author stream; append-only | add new ADRs; never edit another stream's ADR (supersede it instead) |
| `docs/MASTER_BUILD_PLAN.md`, `docs/PROJECT_ORGANISATION.md`, root `CLAUDE.md`, `README.md`, `.gitignore`, `.env.example` | **Coordinator** (the user, or a coordination session) | propose a change in your report; do not edit silently |

Exceptions: a stream may append **its own section** to root `README.md` and `.env.example`
(clearly headed `## iOS`, `## Backend`, `## Studio`). Never edit another stream's section.

### Responsibility split for cross-cutting concerns

| Concern | Backend | iOS | Studio |
|---|---|---|---|
| Content model & validation rules | Defines + enforces | Validates on decode, rejects unknown types gracefully | Mirrors rules for UX only; backend is final |
| Publishing & versioning | Owns | Consumes manifest | Triggers, displays results |
| Asset storage | Presigned URLs, checksums, CDN URLs | Downloads, verifies checksum, caches | Uploads via presigned URL, previews |
| Rewards/XP rules | Serves `reward_configuration` | Computes locally from config, emits idempotent events | Edits configuration (later milestone) |
| Progress | Idempotent sync, reconciliation | Local event queue, offline-first | Not involved (no child data in Studio) |
| Auth | Issues tokens, RBAC | Anonymous installation identity only (v1) | Admin login, role-aware UI |
| Seed content | Imports `contracts/seed` into DB | Bundles `contracts/seed` as first-install package | — |

---

## 4. Shared resources

| Resource | Location | Notes |
|---|---|---|
| API contract | `contracts/openapi.yaml` | OpenAPI 3.1, all endpoints under `/v1` |
| JSON Schemas | `contracts/schemas/*.schema.json` | Exercise configuration, progress events, content package |
| Example payloads | `contracts/examples/*.json` | Golden fixtures. Backend tests assert responses match; iOS tests decode them; Studio tests type-check/mock with them |
| Seed content | `contracts/seed/` | Produced once from `KashirWords/Learning/Content/*.json` + MP3s (see ADR-0003). Legacy files stay in place until the migration is proven |
| Database schema | `services/api` Fluent migrations, documented in `docs/DATA_MODEL.md` | Backend-only. Other streams never read the DB directly |
| Local infra | `infra/local-development/docker-compose.yml` | Postgres 16, MinIO, API. Ports in §5.3 |
| Environment variables | `.env.example` (+ per-app `.env.example`) | Real `.env` files are git-ignored |
| Decisions | `docs/DECISIONS/` | ADR-NNNN-title.md, numbered globally; claim a number by committing it |

---

## 5. How the streams communicate and integrate

### 5.1 Contract-first process

1. `contracts/openapi.yaml` v0.1 is a **draft** written during Phase 0. The **Backend stream
   owns finalising it** (Backend M1) because the data model drives it.
2. Any change to `contracts/**` happens on a short-lived branch `contract/<topic>` that touches
   **only** `contracts/**` and `docs/API_CONTRACT.md` (plus an ADR if it is breaking).
3. The change is merged into `BUILDING_WITH_CLAUDE` **before** any implementation that depends
   on it. Each stream then rebases/merges the integration branch into its own branch.
4. Breaking changes (removing/renaming fields, changing semantics) need an ADR and a bump of
   `info.version` in the OpenAPI file. Additive optional fields do not.
5. A stream that needs something from another stream writes a request in its milestone report
   under **"Cross-stream requests"**. The user relays it. Sessions never edit each other's code.

### 5.2 Integration test points

| Checkpoint | When | Proves |
|---|---|---|
| **I-1 Contract freeze v1.0** | After Backend M2 | Content + admin endpoints stable enough for Studio and iOS to build against |
| **I-2 Studio ↔ Backend** | Studio M3 + Backend M3 | An editor logs in, creates a word, uploads MP3, publishes |
| **I-3 iOS ↔ Backend content** | iOS M2 + Backend M3 | iOS fetches the manifest from local backend and activates a package |
| **I-4 Progress sync** | iOS M6 + Backend M4 | Retried events never award XP twice |
| **I-5 End-to-end** | Phase 8 | The 10-step journey in master plan §10 |

### 5.3 Local development defaults

| Service | Port | Base URL |
|---|---|---|
| API (Vapor) | 8080 | `http://localhost:8080/v1` |
| Studio (Next.js) | 3000 | `http://localhost:3000` |
| PostgreSQL | 5432 | — |
| MinIO (S3 API / console) | 9000 / 9001 | `http://localhost:9000` |

iOS Simulator reaches the API at `http://localhost:8080`. The base URL is build-configuration
data (`.xcconfig`), never hardcoded in Swift source.

### 5.4 Mocks are labelled

Before I-1/I-2/I-3, Studio and iOS may use **contract-generated mocks**. Every mock lives in a
folder or file named `*Mock*`/`mocks/`, is selected only by an explicit dev flag, and is listed
under "Known limitations" in every report. A mock is never described as an integration.

---

## 6. Git branching and worktree strategy

### 6.1 Branches

```text
main                          old release line — untouched
V2_Attempt                    SwiftUI rework — untouched (baseline snapshot)
BUILDING_WITH_CLAUDE          integration branch for the platform (protected by convention)
├── ios/<milestone-slug>      iOS stream     e.g. ios/m0-move-to-apps-ios
├── backend/<milestone-slug>  Backend stream e.g. backend/m0-vapor-skeleton
├── studio/<milestone-slug>   Studio stream  e.g. studio/m0-next-skeleton
└── contract/<topic>          contract changes, any stream, contracts/** only
```

Rules:

- One branch per milestone. Small, reviewable commits.
- A stream branch may only contain changes inside the stream's owned paths (§3).
  Check before every commit: `git diff --name-only BUILDING_WITH_CLAUDE...HEAD`.
- Merge into `BUILDING_WITH_CLAUDE` only after the milestone's tests pass and the user has
  reviewed the report. Prefer a PR on GitHub (`base: BUILDING_WITH_CLAUDE`).
- Before starting each milestone, bring in the latest integration branch:
  `git merge BUILDING_WITH_CLAUDE` (or rebase if the branch is not shared).
- Never force-push `BUILDING_WITH_CLAUDE`, `main` or `V2_Attempt`.

### 6.2 Worktrees — one per session

Each Claude Code session runs in its **own Git worktree** so the three sessions never share a
working directory, index or build folder:

```text
~/workspace/KashirWords            coordinator checkout (BUILDING_WITH_CLAUDE)
~/workspace/KashirWords-ios        worktree → ios/*
~/workspace/KashirWords-backend    worktree → backend/*
~/workspace/KashirWords-studio     worktree → studio/*
```

Created with (from the main checkout, after the Phase 0 docs are committed):

```bash
git worktree add ../KashirWords-ios     -b ios/m0-move-to-apps-ios     BUILDING_WITH_CLAUDE
git worktree add ../KashirWords-backend -b backend/m0-vapor-skeleton   BUILDING_WITH_CLAUDE
git worktree add ../KashirWords-studio  -b studio/m0-next-skeleton     BUILDING_WITH_CLAUDE
```

Notes:

- Xcode DerivedData, `.build/` and `node_modules/` are per-worktree, so builds never collide.
- Docker Compose: only **one** stack runs at a time on the default ports. The backend session
  owns starting/stopping it; Studio/iOS sessions use the running stack or ask.
- Do not check out the same branch in two worktrees (Git refuses; don't work around it).
- Remove a worktree only after its branch is merged: `git worktree remove ../KashirWords-ios`.

### 6.3 Merge order to avoid conflicts

Owned paths do not overlap, so stream merges are conflict-free by construction. The only
shared files are `contracts/**`, root `README.md`, `.env.example` and `docs/DECISIONS/`.

1. `contract/*` branches merge first.
2. Then stream branches, in any order.
3. ADR numbers: claim the next number by committing the ADR file on your branch; if two streams
   collide, the later merge renumbers its own ADR.
