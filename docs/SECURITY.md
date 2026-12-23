# Security — Backend

Owner: Backend stream. Describes what the API does **today (B2)**. Items marked *(B3)*–*(B5)* are
planned, not in place. Decisions: ADR-0013.

## Admin sign-in

- **Accounts.** The first account comes from the `create-admin` command; others from
  `/v1/admin/users` (superAdmin). There is no default account and no self-registration.
- **Passwords.** 12–1024 characters, no composition rules. Stored as Bcrypt (cost 12) of the
  password's SHA-256, because Bcrypt alone ignores everything after 72 bytes. Never logged, audited
  or returned; `create-admin` does not accept one as an argument.
- **Login answers do not reveal accounts.** Unknown email, wrong password and deactivated user give
  the same response, and an unknown email costs the same Bcrypt work.
- **Access tokens.** JWT, HMAC-SHA-256, 15 minutes. Issuer, audience, expiry and token type are
  checked. On every request the API also checks that the user is active and the session is live and
  reads the current roles, so logout, deactivation and role changes apply immediately.
- **Refresh tokens.** 256 random bits, single use, 14 days, stored only as SHA-256. Presenting a
  used token ends the whole session. Changing a password ends the user's other sessions.
- **Last super admin.** The last active superAdmin cannot be demoted or deactivated.

## Authorisation

The role matrix is in `docs/API_CONTRACT.md` §3 and in code in
`Modules/RolesAndPermissions/Roles.swift`. It is enforced on the route and again in the service. A
test calls every admin route anonymously and as each role, and fails for a route it does not know.

`legacy` written forms reach learners without review, so the API accepts that status only where the
seed import put it. Otherwise it would be a way around `verified`.

## Rate limits

`/auth/login`: 5 per minute per email and address, 20 per minute per address. `/auth/refresh`: 30
per minute per session. `/auth/password`: 5 per minute per user.

- Counters live in each API process: with N instances the limit is up to N times higher, and a
  restart clears them. Use a shared store or the proxy's limiter before running several instances.
- The address is the TCP peer. Studio's server calls the API for all editors, so they share one
  address; with `TRUST_PROXY_HEADERS=true` the last `X-Forwarded-For` value is used. Enable it only
  where every caller is a proxy that sets the header, otherwise anyone can choose their address.

## Input and data

- All SQL values are bound parameters; search wildcards are escaped.
- Bodies are limited to 1 MB. Text length, IDs and references are validated before writing.
- Every admin change writes an audit entry in the same transaction. The table rejects updates and
  deletes. Entries hold the actor's email; they never hold passwords or tokens.
- Unexpected errors are described only outside production.

## Secrets

`JWT_SIGNING_KEY` (32 bytes or more) and `DATABASE_URL` come from the environment; production
refuses to start without them. Changing the signing key ends all access tokens; refresh tokens keep
working. Defaults in `infra/local-development` are for a stack bound to `127.0.0.1` only.

## Not in place yet

Upload verification *(B3)*; learner installation tokens *(B4)*; CORS, security headers, HTTPS
guidance, backups and error monitoring *(B5)*; removal of expired refresh tokens *(B5)*; password
reset by email and multi-factor sign-in (not planned for v1 — a superAdmin creates a new account).
