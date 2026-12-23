# Kashir Words API (`services/api`)

Owner: Backend stream. Swift 6 (language mode 6) · Vapor 4 · Fluent + PostgreSQL 16 · S3-compatible
storage (RustFS locally, ADR-0008). Modular monolith — see `docs/BACKEND_IMPLEMENTATION.md`.

Status: **B1** — B0 skeleton (health endpoints, configuration, structured logging, request IDs,
contract-shaped errors, Docker stack) plus the full database schema (11 migrations, 32 tables,
`docs/DATA_MODEL.md`) and contract tests for `contracts/` v1.0.0-rc.1. No domain endpoints or
auth yet (B2).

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
`S3_LOCAL_ACCESS_KEY`, `S3_LOCAL_SECRET_KEY`. There is no admin account yet — the
`create-admin` command arrives with auth in B2.

## Run natively

```bash
cd services/api
cp ../../.env.example .env        # git-ignored; Vapor loads .env from the working directory
swift run App serve               # http://127.0.0.1:8080
swift run App migrate --yes       # apply the schema (docs/DATA_MODEL.md)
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

`S3_*`, `JWT_*`, token TTLs and `CORS_ALLOWED_ORIGINS` are documented in `.env.example` and wired
in later milestones (B2–B5).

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

PostgreSQL tests (migrations up/down/up, schema constraints) are skipped, and reported as
skipped, when `TEST_DATABASE_URL` is unset. They wipe the `public` schema of that database and
refuse to run unless its name ends in `_test`.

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
  Modules/<Module>/Migrations/   M002–M011 (one per domain module)
Tests/AppTests/      health, middleware, configuration/logging, UUIDv5, PostgreSQL (migrations, constraints)
Tests/ContractTests/ contracts/ validation and seed-fixture checks
Migrations/          pointer to per-module migrations
```
