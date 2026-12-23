# Kashir Words API (`services/api`)

Owner: Backend stream. Swift 6 (language mode 6) · Vapor 4 · Fluent + PostgreSQL 16 · S3-compatible
storage (RustFS locally, ADR-0008). Modular monolith — see `docs/BACKEND_IMPLEMENTATION.md`.

Status: **B2** — health endpoints and Docker stack (B0), database schema (B1), and now admin
sign-in with rotating sessions, roles, admin users, editing of words, categories, lessons and
learning paths, the audit log, the dashboard counts, and the seed import. Not there yet: uploads,
validation, publishing and public content (B3), learner progress (B4), CORS and hardening (B5).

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

On start, the one-shot `api-setup` service applies migrations and imports `contracts/seed` as
drafts. Existing items are never changed, so restarting keeps edits made in Studio.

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
swift run App seed                # import ../../contracts/seed as drafts
swift run App create-admin        # asks for email, name and password
```

With the Docker stack running, `DATABASE_URL` from `.env.example` reaches its Postgres. Add
`S3_HEALTHCHECK_URL=http://localhost:9000/health` to include storage in readiness.

## Configuration

Read from the process environment and `.env` / `.env.<environment>` (see the `## Backend` section
of the root `.env.example`).

| Variable | Default | Purpose |
|---|---|---|
| `APP_ENV` | `development` | Vapor environment when no `--env` flag is given (process env only) |
| `API_HOST` / `API_PORT` | `127.0.0.1` / `8080` | Bind address |
| `DATABASE_URL` | — | PostgreSQL URL. Required in production; without it readiness is 503 |
| `S3_HEALTHCHECK_URL` | — | Storage health URL probed by readiness (RustFS: `/health`) |
| `READINESS_TIMEOUT_SECONDS` | `2` | Per-check timeout for `/v1/health/ready` |
| `LOG_LEVEL` | `info` | trace, debug, info, notice, warning, error, critical |
| `LOG_FORMAT` | `json` in production, else `text` | `json` = one JSON object per line (process env only) |
| `APP_VERSION` | `dev` | Reported by the health endpoints |
| `JWT_SIGNING_KEY` | random per start | Signs access tokens; at least 32 bytes. Required in production |
| `ACCESS_TOKEN_TTL_SECONDS` / `REFRESH_TOKEN_TTL_SECONDS` | `900` / `1209600` | Token lifetimes |
| `TRUST_PROXY_HEADERS` | `false` | Use the last `X-Forwarded-For` address for login limits (only behind a proxy that sets it) |

`S3_*` (except the health URL) and `CORS_ALLOWED_ORIGINS` are documented in `.env.example` and
wired in B3 and B5.

## Admin API

Endpoints and shapes: `contracts/openapi.yaml`; rules: `docs/API_CONTRACT.md`; security design:
`docs/SECURITY.md` and ADR-0013. How a change is processed:

1. `AdminAuthMiddleware` checks the token, then that the user is active and the session is live.
2. `RequirePermission` checks the role (`Modules/RolesAndPermissions/Roles.swift` is the matrix).
3. The service re-checks the permission, locks the draft, checks `If-Match`, validates everything
   and reports all problems at once, writes, and adds the audit entry — in one transaction.

## Health endpoints

- `GET /v1/health/live` → `200 {"status":"live","version":"…"}`. Never touches dependencies.
- `GET /v1/health/ready` → `200 {"status":"ready","version":"…","checks":[{"name":"database","status":"up","durationMs":2}, …]}`
  when PostgreSQL answers `SELECT 1` and (if configured) the storage health URL returns 2xx;
  otherwise `503` with the contract `Error` body (`code: "not_ready"`).

The storage check is a reachability probe of the storage server's health URL, **not** an authenticated bucket
check; B3 replaces it with a signed `HeadBucket` through the S3 client.

Every response carries `X-Request-ID` (a well-formed incoming one is reused). Errors use the
contract `Error` shape `{code, message, requestId}`.

## Tests

```bash
cd services/api
scripts/ci.sh                     # swift build --build-tests && swift test
# with the Docker stack running, also run the PostgreSQL integration tests:
TEST_DATABASE_URL='postgres://kashir:kashir@localhost:5432/kashir_words_test?sslmode=disable' swift test
```

`scripts/test-parallel.sh` runs the same tests in four groups at once, each on its own disposable
database in the Docker stack (created on first use).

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
  Shared/            AppConfig, APIError (+ middleware), RequestIDMiddleware, JSONLogHandler
  Shared/Database/   SQLMigration helper, M001 foundation
  Modules/Health/    HealthController, ReadinessCheck implementations
  Modules/<Module>/  controller, service (rules), repository (SQL), Migrations/ (M002–M011)
  Commands/          create-admin, seed
Tests/ContractKit/   loads contracts/ and validates JSON against it
Tests/AppTests/      endpoints, permissions, seed import, migrations, constraints, health, configuration
Tests/ContractTests/ contracts/ validation and seed-fixture checks
Migrations/          pointer to per-module migrations
```
