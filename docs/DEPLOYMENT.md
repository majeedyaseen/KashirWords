# Deployment — Backend and Studio

Owner: Backend stream. How to run the API and Studio in staging or production, back them up
and restore them.
**No environment exists yet.** The setup below was tried on a developer machine only, never on a
public host. Security rules: `docs/SECURITY.md`. Reasons: ADR-0020, ADR-0023.

## What runs where

| Part | Reference setup (`infra/deployment/`) |
|---|---|
| HTTPS | Caddy, with automatic certificates. The only service with open ports (80, 443) |
| API | The image from `services/api/Dockerfile`, one instance |
| Studio | The image from `apps/studio/Dockerfile`. Keeps no data of its own |
| Database | PostgreSQL 16 in a container, reachable only from the API and the tools |
| Files | An external S3-compatible bucket (not included) |

A managed platform and a managed PostgreSQL work too: run the same image with the same variables and
keep the rules under "Without the reference setup".

Use separate hosts, databases, buckets and secrets for staging and production. Never copy
production data to staging.

## First deployment

You need a host with Docker and Compose v2, two domain names that point to it (one for the API, one
for Studio, e.g. `api.` and `studio.`), and a bucket with credentials limited to it. The bucket's keys
need `s3:GetObject`, `s3:PutObject`, `s3:DeleteObject` and `s3:ListBucket`; the `bucket` step also
needs the rights to change the bucket's policy, CORS,
lifecycle and versioning, so run it with an administrator's keys and give the API the limited ones.

```bash
git clone <repository> && cd KashirWords
docker build -t kashir-words-api:$(git rev-parse --short HEAD) services/api
docker build -t kashir-words-studio:$(git rev-parse --short HEAD) apps/studio
cd infra/deployment
cp .env.example .env && chmod 600 .env     # fill it in; the versions are the tag above
docker compose run --rm bucket             # storage rules
docker compose up -d                       # migrates, then starts
docker compose run --rm app seed --from /repo/contracts/seed --recordings /repo/KashirWords,/repo/apps/ios/KashirWords --publish
docker compose run --rm app create-admin --email you@example.com --name "Your name"
```

Compiling the API needs far more memory than running it. For a small host, build the images on
another machine with the same processor type and copy them over
(`docker save <image> | ssh <host> docker load`), or use a private registry.

Then check:

```bash
curl -i https://$API_DOMAIN/v1/health/ready          # 200, with Strict-Transport-Security
curl -i https://$API_DOMAIN/metrics                  # 404: not public
curl -i $STUDIO_ORIGIN/login                         # 200
docker compose run --rm app verify-content           # no problems found
```

Sign in to Studio with the account from `create-admin`. The iOS app gets the base URL
`https://<API_DOMAIN>/v1`; Studio already reaches the API inside the host.

## Settings

`infra/deployment/.env.example` lists what to fill in; `services/api/README.md` and
`apps/studio/README.md` describe every variable. Studio answers 503 with the reason when its settings are
wrong. The API refuses to start in production without `DATABASE_URL`, `JWT_SIGNING_KEY` and storage, with an
`http` origin in `CORS_ALLOWED_ORIGINS`, or with the storage mock.

**Database connections:** the API opens up to `DATABASE_CONNECTIONS_PER_CORE` (4) per CPU core and
instance. Keep the total below the server's `max_connections` (100 by default).

## New version

1. Build and tag the images, as above.
2. Back up: `docker compose run --rm backup`.
3. Set `API_VERSION` and `STUDIO_VERSION` in `.env` and run `docker compose up -d`. Migrations run
   first; if they fail, the new API does not start. Expect a few seconds without an API: the app keeps
   working offline.

A new Studio alone needs only `STUDIO_VERSION` and `docker compose up -d studio`. When the contract
changed, update the API first.

**Going back:** set the previous versions and run `docker compose up -d`. This is safe as long as
the new version had no migration that the old one cannot work with; the release notes must say so. If
it had, restore the backup from step 2. Do not run `migrate --revert` in production: it deletes data.

Content mistakes need no deployment: roll back in Studio (`docs/CONTENT_WORKFLOW.md`).

## Daily jobs

On the host, for example with cron (times in UTC):

```cron
15 2 * * *  cd /srv/KashirWords/infra/deployment && docker compose run --rm backup
45 2 * * *  cd /srv/KashirWords/infra/deployment && docker compose run --rm app cleanup
```

`cleanup` removes sessions that can no longer be used and closes uploads abandoned for a day. Let
your scheduler alert you when a job fails; both exit with an error.

## Backups

| What | How | Restores |
|---|---|---|
| Database | `backup`: a compressed `pg_dump` with a SHA-256 file, kept `BACKUP_KEEP_DAYS` (30) | Everything except files |
| Files | Bucket versioning, switched on by the `bucket` step | Replaced or deleted files |

- **Copy backups off the host**, encrypted, e.g. to another provider. The script does not do this. On
  the same disk they do not survive the loss of the host.
- A backup holds editors' emails, password hashes and learners' progress. Protect it like the database.
- With a daily backup, up to a day of edits and progress can be lost. The app does not send accepted
  progress again. For less, use a managed PostgreSQL with point-in-time recovery.
- Deleted learner data stays in backups until they expire, so `BACKUP_KEEP_DAYS` is part of the
  retention promise.
- **Practise a restore** before launch and every few months.

## Restore

A restore always creates a new database. The damaged one stays until you delete it.

```bash
cd infra/deployment
docker compose stop api                                        # no more writes
ls backups/
docker compose run --rm restore kashir-words-<time>.dump kashir_words_restored
# set POSTGRES_DB=kashir_words_restored in .env, then:
docker compose up -d
docker compose run --rm app verify-content
```

`verify-content` compares every published version and file with its SHA-256. For a missing or damaged
file, bring back the earlier version of that object in the bucket, then run it again.

On a new host, copy `.env` (kept in a password manager), start only the database with
`docker compose up -d postgres`, and restore under a name that does not exist yet.

After a restore, sessions are as old as the backup: some editors must sign in again. An app whose
session is unknown to the server must register again under a new ID.

## Monitoring

- **Is it up?** Check `GET /v1/health/ready` from outside, every minute.
- **Is Studio up?** Check `GET /login` on its address. Its log: `docker compose logs studio`.
- **Errors.** Set `ERROR_WEBHOOK_URL` to receive each unexpected error as a short JSON POST, at most one
  per route and error type per minute. Its `text` field suits chat webhooks. The request ID in it finds
  the full entry: `docker compose logs api | grep <request-id>`. No service has been connected yet.
- **Metrics.** `GET /metrics` in Prometheus format, with `METRICS_TOKEN` as bearer token, from inside the
  `edge` network (`api:8080`). Request counts and durations per route, and:

| Metric | Watch for |
|---|---|
| `http_request_errors_total` | Any steady rate of 5xx |
| `http_request_duration_seconds` | Rising times |
| `kw_login_failures_total`, `kw_rate_limited_total` | Password guessing |
| `kw_progress_events_total{status="rejected"}` | An app version that sends wrong events |

- **Logs** are JSON on standard output, kept by Docker up to 50 MB per service. They contain request
  IDs and failed sign-ins, no tokens or passwords.
- **Disk space and certificates** of the host are not monitored by any of this.

## Secrets

Kept in `.env` on the host (mode 600) and in a password manager, never in Git.

| Secret | How to change it | Effect |
|---|---|---|
| `JWT_SIGNING_KEY` | New value, `docker compose up -d` | Access tokens end; clients refresh by themselves |
| `STUDIO_SESSION_SECRET` | New value, `docker compose up -d` | Every editor must sign in again |
| `POSTGRES_PASSWORD` | `ALTER USER` in the database first, then `.env` | The variable alone changes nothing on an existing database |
| Storage keys | New keys, `.env`, `up -d`, delete the old ones | Open upload URLs stop working |
| `METRICS_TOKEN`, `ERROR_WEBHOOK_URL` | New value, `up -d` | None |

## Without the reference setup

- HTTPS everywhere; redirect or refuse HTTP. The API itself speaks HTTP and must not be reachable
  directly.
- `TRUST_PROXY_HEADERS=true` only if every request passes a proxy that sets or appends to
  `X-Forwarded-For`. The API uses the last entry, so exactly one proxy may add to it.
- Do not expose `/metrics`.
- **Studio elsewhere** (e.g. Vercel): give it `STUDIO_API_BASE_URL=https://<API_DOMAIN>/v1` and
  `STUDIO_SESSION_SECRET`, set `STUDIO_ORIGIN` to its address, and take the Studio site out of the
  `Caddyfile` and the `studio` service out of the Compose file.
- Do not compress `/v1/admin/*` in the proxy: it weakens the `ETag` that editing depends on.
- A managed database needs `sslmode=verify-full` in `DATABASE_URL`, or `require` if its certificate cannot
  be checked.
- Run `migrate --yes` once per release, before the new instances start.
- **Several instances:** login limits are counted per instance. Add a limit at the proxy first.
- With a CDN, set `S3_PUBLIC_READ=0` for the `bucket` step and let only the CDN read `assets/`, `packages/`
  and `manifests/`. Files there never change, so cache them for as long as you like.

## Before the first public release

- [ ] Owner: decide how long learner data is kept and how it is deleted (`docs/SECURITY.md`)
- [ ] Owner: choose host, domain, bucket and where alerts go
- [ ] Staging deployed; Studio and the iOS app tested against it
- [ ] Backups copied off the host, and one restored
- [ ] Uptime check and `ERROR_WEBHOOK_URL` connected, one test alert received
