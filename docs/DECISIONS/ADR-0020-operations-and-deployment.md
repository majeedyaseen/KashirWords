# ADR-0020: Operations and deployment
- Status: Proposed
- Date: 2026-12-25
- Stream: Backend

## Context
B5 prepares the API for staging and production. No host, domain, storage provider or monitoring
service has been chosen, so nothing may depend on one, and nothing may pretend to be connected.

## Decision
1. **Reference deployment: one host with Docker Compose** (Caddy, API, PostgreSQL) and an external S3
   bucket. The image and its variables are the real interface; any container platform can run them.
2. **Errors go to a webhook we define** (`ErrorReporter`). Reports hold the route pattern, error type
   and request ID, never the message, path, body or address: they leave our servers, and the learners
   are children.
3. **Metrics in Prometheus format at `/metrics`,** outside `/v1` and the contract. The route exists only
   when a token is configured, and the proxy does not forward it.
4. **HSTS only in production, without `includeSubDomains`:** we do not know what else the domain serves.
5. **Restores create a new database,** so a mistake cannot destroy the old one. `verify-content` proves
   the result against the stored SHA-256 values.
6. **Clean-up is a command,** run by the host's scheduler, not a timer in the API: several instances would
   all run it. An installation's used refresh token stays while its replacement is unused, because
   the app may still need it (ADR-0018).
7. **One script sets the bucket rules** locally and in production, so local work tests the real rules.

## Consequences
- One host means a few seconds of downtime per release and up to a day of lost data in a disaster.
  The app works offline, so this is acceptable for v1; a managed database improves it without code changes.
- Rate limits stay per process. More than one instance needs a limit at the proxy.

## Alternatives considered
- Sentry or a similar SDK: no maintained official one for Swift on servers, and it collects more than we want.
- Kubernetes: more to operate than one API needs.
- `restore` over the existing database: shorter, but irreversible.
