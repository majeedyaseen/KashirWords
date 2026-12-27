# ADR-0023: Studio runs next to the API
- Status: Proposed
- Date: 2026-12-27
- Stream: Coordinator (Backend and Studio)

## Context
The reference deployment (ADR-0020) covered the API and the database, but not Studio. Editors need
Studio at a public address before content can change without a new app version.

## Decision
1. **Studio is a container in the same Compose setup,** behind the same Caddy, at its own host name.
   `STUDIO_ORIGIN` is that address for the proxy, the API's CORS list and the bucket's upload rule.
2. **Studio calls the API inside the host** (`http://api:8080/v1`), so editing does not depend on
   the public address or its certificate.
3. **The image is built from Next.js's standalone output,** switched on only for the image
   (`STUDIO_BUILD_STANDALONE`), because `next start` and the browser tests do not support it.
4. **The API does not depend on Studio.** The proxy starts without it, and Studio has its own version.
5. **The proxy adds Studio's security headers:** HSTS, no framing, no indexing.

## Consequences
- One host failure takes both down. The iOS app keeps working offline.
- Editors still share one address for the API's login limit (`docs/SECURITY.md`).
- Learners' API and Studio share memory and CPU. Images should be built elsewhere than on a small host.

## Alternatives considered
- Vercel: less to operate, but a second provider, and its free plan excludes commercial use. It
  still works: see "Without the reference setup" in `docs/DEPLOYMENT.md`.
- A static export: not possible, because Studio keeps sessions on its server (ADR-0007).
