# Kashir Words API (`services/api`)

Owner: Backend stream. Swift 6 (language mode 6) · Vapor 4 · Fluent + PostgreSQL 16 · S3-compatible
storage (RustFS locally, ADR-0008). Modular monolith — see `docs/BACKEND_IMPLEMENTATION.md`.

Status: **B5** — health and Docker stack (B0), database schema (B1), admin sign-in, roles, content
editing, audit log and seed (B2), uploads, publishing, rollback and public content (B3),
anonymous app installations and progress sync (B4), and now security headers, CORS, metrics, error
reports, maintenance commands and a deployment setup. No environment exists yet.

## Requirements

- Swift 6.0+ toolchain (tested with 6.4.3 on macOS)
- Docker with Compose v2 for the local stack and the PostgreSQL integration tests

## Run with Docker (recommended for other streams)

From the repository root:

```bash
docker compose -f infra/local-development/docker-compose.yml up -d --build
curl -i http://localhost:8080/v1/health/ready
infra/local-development/smoke.sh
docker compose -f infra/local-development/docker-compose.yml down        # stop (keeps data)
docker compose -f infra/local-development/docker-compose.yml down -v     # stop and wipe data
```

| Service | URL | Notes |
|---|---|---|
| API | `http://localhost:8080/v1` | `GET /v1/health/live`, `GET /v1/health/ready` |
| PostgreSQL 16 | `localhost:5432` | dev DB `kashir_words`, test DB `kashir_words_test` |
| RustFS S3 API / console | `http://localhost:9000` / `http://localhost:9001` | bucket `kashir-words-assets` created at start-up |

All ports bind to `127.0.0.1`. The compose file has throwaway **local-only** default credentials
(Postgres user/password `kashir`, storage access key `kashir-local`); override them in
`infra/local-development/.env` (git-ignored) with `POSTGRES_USER`, `POSTGRES_PASSWORD`,
`S3_LOCAL_ACCESS_KEY`, `S3_LOCAL_SECRET_KEY`.

On start, the one-shot `api-setup` service applies migrations, imports `contracts/seed`, uploads the
released app's 61 recordings and publishes them as version 1, so `GET /v1/content/manifest` works
straight away. Restarting keeps edits made in Studio, and never publishes a second time.

### Create an admin account

There is no default account and none is ever committed. Run this once; the password (12 characters
or more) is typed at a hidden prompt:

```bash
docker compose -f infra/local-development/docker-compose.yml exec api ./App create-admin --email you@example.com --name "Your name" --env development
```

`--role` is `superAdmin` (default), `publisher` or `contentEditor`. For scripts, `--password-stdin`
reads the password from standard input. Further users are created through `/v1/admin/users`.

## Run natively

```bash
cd services/api
cp ../../.env.example .env        # git-ignored; Vapor loads .env from the working directory
swift run App serve               # http://127.0.0.1:8080
swift run App migrate --yes       # apply the schema (docs/DATA_MODEL.md)
swift run App seed --recordings ../../KashirWords --publish   # seed, recordings, version 1
swift run App create-admin        # asks for email, name and password
```

With the Docker stack running, `.env.example` reaches its Postgres and storage. Without Docker
storage, `STORAGE_DRIVER=local-mock` keeps files in a local folder. That is a **mock** for
development: it does not enforce signed headers as S3 does, and production refuses to start with it.

## Configuration

Read from the process environment and `.env` / `.env.<environment>` (see the `## Backend` section
of the root `.env.example`).

| Variable | Default | Purpose |
|---|---|---|
| `APP_ENV` | `development` | Vapor environment when no `--env` flag is given (process env only) |
| `API_HOST` / `API_PORT` | `127.0.0.1` / `8080` | Bind address |
| `DATABASE_URL` | — | PostgreSQL URL. Required in production; without it readiness is 503 |
| `S3_BUCKET`, `S3_REGION` | —, `us-east-1` | Bucket. Required in production; without it uploads and publishing answer 503 |
| `S3_ENDPOINT` | AWS | S3-compatible endpoint the API uses |
| `S3_PUBLIC_ENDPOINT` | `S3_ENDPOINT` | Endpoint browsers use for uploads, when it differs (Docker) |
| `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY` | SDK default chain | Credentials; leave empty to use an instance role |
| `ASSET_PUBLIC_BASE_URL` | — | Where learners download files (CDN or bucket). Required with `S3_BUCKET` |
| `STORAGE_DRIVER`, `LOCAL_STORAGE_MOCK_DIR` | `s3`, `.local-storage-mock` | `local-mock` selects the storage mock |
| `READINESS_TIMEOUT_SECONDS` | `2` | Per-check timeout for `/v1/health/ready` |
| `LOG_LEVEL` | `info` | trace, debug, info, notice, warning, error, critical |
| `LOG_FORMAT` | `json` in production, else `text` | `json` = one JSON object per line (process env only) |
| `APP_VERSION` | `dev` | Reported by the health endpoints |
| `JWT_SIGNING_KEY` | random per start | Signs access tokens; at least 32 bytes. Required in production |
| `ACCESS_TOKEN_TTL_SECONDS` / `REFRESH_TOKEN_TTL_SECONDS` | `900` / `1209600` | Token lifetimes |
| `INSTALLATION_REFRESH_TOKEN_TTL_SECONDS` | `34560000` (400 days) | How long an app installation may stay away before it must register again |
| `TRUST_PROXY_HEADERS` | `false` | Use the last `X-Forwarded-For` address for login limits (only behind a proxy that sets it) |
| `CORS_ALLOWED_ORIGINS` | none | Browser origins that may call the API, comma-separated; `https` only in production |
| `DATABASE_CONNECTIONS_PER_CORE` | `4` | Upper limit of open database connections per CPU core |
| `METRICS_TOKEN` | — | Bearer token for `GET /metrics`, at least 32 bytes. Without it the route does not exist |
| `ERROR_WEBHOOK_URL` | — | Receives a short JSON report of each unexpected error. Without it errors are only logged |

## Admin API

Endpoints and shapes: `contracts/openapi.yaml`; rules: `docs/API_CONTRACT.md`; security design:
`docs/SECURITY.md` and ADR-0013. How a change is processed:

1. `AdminAuthMiddleware` checks the token, then that the user is active and the session is live.
2. `RequirePermission` checks the role (`Modules/RolesAndPermissions/Roles.swift` is the matrix).
3. The service re-checks the permission, locks the draft, checks `If-Match`, validates everything
   and reports all problems at once, writes, and adds the audit entry — in one transaction.

## Uploads and publishing

- **Upload:** the browser PUTs to `uploads/<id>` (private). `complete` checks size, SHA-256, real
  type and structure, then copies the bytes to `assets/<id>/v<n>.<ext>`, which never changes.
- **Validate:** `DraftReview` holds every rule and produces both the report and the content.
- **Publish:** uploads `packages/v<n>/<sha256>.json` and the manifest, then makes the version active
  in one transaction. If anything fails, learners keep the previous version.
- **Roll back:** publishes an old snapshot under a new number. The draft stays as it is.

Rules: `docs/API_CONTRACT.md` §7–8. Reasons: ADR-0017.

## Learner progress

- `POST /v1/installations` gives an anonymous app installation its own session.
- `POST /v1/progress/sync` applies a batch of events in one transaction, one batch at a time per
  installation. `ProgressEvent` checks an event, `ProgressState.apply` holds every rule (no database),
  `ProgressRepository` loads and saves.
- Events are the source of truth and never change; totals, lesson results and streaks follow from them.

Rules: `docs/API_CONTRACT.md` §9 and `docs/OFFLINE_SYNC.md`. Reasons: ADR-0018.

## Operations

Deploying, backups, restore and monitoring: `docs/DEPLOYMENT.md`. Commands besides `migrate`, `seed` and
`create-admin`:

- `cleanup` removes sessions that can no longer be used and closes abandoned uploads. Run it daily.
- `verify-content` compares every published version and file with its SHA-256. Run it after a restore.

## Health endpoints

- `GET /v1/health/live` → `200 {"status":"live","version":"…"}`. Never touches dependencies.
- `GET /v1/health/ready` → `200 {"status":"ready","version":"…","checks":[{"name":"database","status":"up","durationMs":2}, …]}`
  when PostgreSQL answers `SELECT 1` and storage answers a signed `HeadBucket`;
  otherwise `503` with the contract `Error` body (`code: "not_ready"`).

Every response carries `X-Request-ID` (a well-formed incoming one is reused). Errors use the
contract `Error` shape `{code, message, requestId}`.

## Tests

```bash
cd services/api
scripts/ci.sh                     # swift build --build-tests && swift test
# with the Docker stack running, also run the PostgreSQL integration tests:
TEST_DATABASE_URL='postgres://kashir:kashir@localhost:5432/kashir_words_test?sslmode=disable' swift test
```

`scripts/test-parallel.sh` runs the same tests in six groups at once, each on its own disposable
database in the Docker stack (created on first use), plus the S3 tests against its storage
(`TEST_S3_ENDPOINT`; they delete what they write).

PostgreSQL tests (migrations, constraints and every endpoint) are skipped, and reported as
skipped, when `TEST_DATABASE_URL` is unset. They wipe the `public` schema of that database and
refuse to run unless its name ends in `_test`.

`Tests/AppTests` drives the real HTTP stack and validates **every response body** against
`openapi.yaml`. The permission test lists every admin route per role and fails if a new route is
not in it.

`Tests/ContractTests` validates every file in `contracts/examples/` against `openapi.yaml` and
`contracts/schemas/` (Draft 2020-12, formats asserted), checks seed IDs are the ADR-0003 UUIDv5
values, and checks that every Kashmiri/English value and MP3 checksum in the fixtures matches the
legacy files verbatim.

## Layout

```text
Sources/App/
  entrypoint.swift  configure.swift  routes.swift
  Shared/            AppConfig, APIError (+ middleware), RequestIDMiddleware, JSONLogHandler, HTTPSecurity
  Shared/Database/   SQLMigration helper, M001 foundation
  Modules/Health/    HealthController, ReadinessCheck implementations
  Modules/Operations/  metrics, error reports
  Modules/<Module>/  controller, service (rules), repository (SQL), Migrations/ (M002–M011)
  Commands/          create-admin, seed, cleanup, verify-content
Tests/ContractKit/   loads contracts/ and validates JSON against it
Tests/AppTests/      endpoints, permissions, seed import, migrations, constraints, health, configuration
Tests/ContractTests/ contracts/ validation and seed-fixture checks
Migrations/          pointer to per-module migrations
```
