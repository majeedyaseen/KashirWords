# infra/

Owner: Backend stream. Other streams may read and request changes (cross-stream requests).

| Path | Contents | Status |
|---|---|---|
| `local-development/docker-compose.yml` | PostgreSQL 16 + RustFS (S3-compatible, ADR-0008) + API for local development; on start it migrates, seeds, uploads the recordings and publishes version 1 | B0, B2, B3 |
| `local-development/postgres-init/` | Creates the disposable `kashir_words_test` database on first start | B0 |
| `local-development/smoke.sh` | curl smoke test against a running stack | B0 |
| `docker/` | Shared image tooling, if needed beyond `services/api/Dockerfile` | not yet needed |
| `deployment/` | Reference deployment: HTTPS proxy, API, Studio, PostgreSQL, bucket rules, backup and restore (`docs/DEPLOYMENT.md`) | B5 — no environments exist yet |

Start the stack from the repository root:

```bash
docker compose -f infra/local-development/docker-compose.yml up -d --build
infra/local-development/smoke.sh
```

Only one stack can run at a time on the default ports (API 8080, Postgres 5432, storage 9000/9001).
Credentials in the compose file are local-only throwaway defaults; override them in
`infra/local-development/.env` (git-ignored). No production endpoints or secrets live here.
