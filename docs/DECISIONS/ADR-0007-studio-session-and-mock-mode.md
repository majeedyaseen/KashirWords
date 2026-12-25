# ADR-0007: Studio sessions — sealed httpOnly cookie, refresh in `proxy.ts`, in-process mock mode
- Status: Proposed
- Date: 2026-12-16
- Stream: Studio

## Context
The Studio brief (§2–3) requires backend tokens to live only in httpOnly cookies handled by a
Next.js server layer, refresh-token rotation, role-aware navigation, and an opt-in mock mode
"built from `contracts/examples/`". The draft contract (v0.1) makes refresh tokens single-use
with family revocation on reuse. `contracts/examples/` does not exist yet. With Next.js 16 and
Cache Components, cookies can only be written in Server Actions, Route Handlers and `proxy.ts`,
not while rendering.

## Decision
- **Session storage:** one cookie `kw_studio_session` holding `{accessToken,
  accessTokenExpiresAt, refreshToken, user}` sealed with iron-session (AES-256-CBC + HMAC) using
  `STUDIO_SESSION_SECRET`. Flags: `HttpOnly`, `SameSite=Lax`, `Path=/`, `Secure` in production,
  14-day upper bound (the API decides the real refresh lifetime). Browser JS never sees tokens.
- **Login / logout** are Server Actions (built-in origin check against CSRF). Login calls
  `POST /auth/login` then `GET /auth/me` and stores the user's roles in the session.
  Logout calls `POST /auth/logout` (best effort) and always clears the cookie.
- **Refresh** happens in `proxy.ts`, which runs before every Studio page and Server Action:
  if the access token expires within 30 s it calls `POST /auth/refresh` once and writes the
  rotated cookie to both the response and the forwarded request. Concurrent requests sharing a
  refresh token share one rotation (in-process coordinator that keeps results for 15 s), so
  parallel requests never trigger the API's reuse detection. A rejected refresh clears the
  cookie and redirects to `/login?reason=expired`.
- **Authorisation:** `proxy.ts` is an optimistic gate only; every page and action verifies the
  session through `lib/auth/dal.ts`. Navigation is filtered by role for UX; the backend is the
  enforcement point and 403s are rendered with `ForbiddenState`.
- **Mock mode** (`STUDIO_API_MODE=mock`, never default): the server-side API client gets a `fetch`
  that answers from MSW handlers in-process (`msw` `getResponse`) instead of the network, with a
  persistent "MOCK DATA — not connected to the backend" banner. Fixtures are typed against the
  generated contract types and live in `apps/studio/lib/mocks/` **until `contracts/examples/`
  exists**; then the handlers will load those files instead. Mock tokens are stateless, so the
  mock rotates refresh tokens but does not detect reuse. Unimplemented endpoints answer 501.

## Consequences
- No browser-visible tokens; no client-side auth state to keep in sync.
- The refresh coordinator is per process: running several Studio instances behind a load
  balancer needs sticky sessions or a shared store (Redis) for the coordinator.
- Mock-mode fixtures are a temporary deviation from "built from `contracts/examples/`".

## Alternatives considered
- Route Handlers under `app/api/auth/*` called with `fetch` from the client: equivalent security
  but needs explicit CSRF handling and loses progressive enhancement.
- Refreshing lazily on 401 inside Server Components: impossible, cookies cannot be set there.
- MSW `setupServer` patching global `fetch` from `instrumentation.ts`: affects every request
  in the process and is less predictable across Next's server bundles.
