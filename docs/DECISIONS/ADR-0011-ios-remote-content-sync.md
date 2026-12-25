# ADR-0011: iOS remote content sync — verify, stage, switch, keep the last valid package
- Status: Proposed
- Date: 2026-12-16
- Stream: iOS

## Context
The app must receive published content without an App Store release and stay fully usable
offline (master plan §8, iOS brief §3). A download can be interrupted, tampered with, malformed,
too new for the installed app, or a server-side rollback to an older version. The canonical
learner endpoints are `GET /content/manifest` and the package/asset URLs it lists
(`contracts/openapi.yaml`; v0.1 on the integration branch, 1.0.0-rc.1 on `contract/v1-core`).

## Decision
- **One sync pipeline** (`ContentSyncService`, an actor): manifest with `If-None-Match` → schema
  gate (`minimumClientSchemaVersion`) → package download → size (when given) and SHA-256 check →
  decode and validate with the same mapper as bundled content → download the assets the learner
  needs next, each size- and SHA-256-verified → stage → rename into `Packages/v<N>` → atomically
  replace `active.json` → prune → trim the asset cache.
- **Nothing unverified is ever readable.** Packages are only renamed into place after every check;
  assets are only written to the cache after their check. A failure at any step leaves the active
  package as it was.
- **Keep the last valid package.** The pointer names the active and the previous version; both are
  kept on disk, everything older is pruned only after a successful activation. At launch the app
  uses active → previous → bundled, whichever maps cleanly, so a damaged file never leaves the
  learner without content.
- **The server decides the version.** Any manifest version different from the active one is
  installed, including an older one (a rollback publication). Same version means up to date.
- **Assets are keyed by asset ID + SHA-256**, never by URL: `Assets/<id>/<sha256>.<ext>`. A bundled
  MP3 with the same ID and hash is reused instead of downloaded.
- **Asset policy: lesson-on-demand + preload.** Activation requires the assets of the next two
  unfinished lessons (and any asset the manifest ties to no lesson); other lessons' assets
  download when the lesson opens. A word whose audio is not on the device is silent, never a crash.
- **Resume, don't restart.** Verified assets stay in the cache when a sync fails, so the next sync
  downloads only what is missing. Transport errors, 408, 429 and 5xx retry with exponential
  backoff (3 attempts); other 4xx do not.
- **Cache size**: 200 MB by default. Unreferenced files go first, then least recently used, never
  the pinned next-lesson assets.
- **Activation takes effect at the next launch**, so a lesson in progress never changes under the
  learner.
- **Networking boundaries**: only `URLSessionTransport` touches `URLSession`; server URLs must be
  http(s); relative URLs resolve under the API root. ATS allows local networking only
  (`NSAllowsLocalNetworking`) so Debug can reach the local dev API; Release has no API URL.
- **Learning-path unit IDs** follow contract 1.0.0-rc.1: `uuid5("unit:<legacy-unit-id>")`
  (previously iOS reused the category ID). Unit IDs are not persisted, so nothing migrates.

## Consequences
- Disk use is at most two packages plus the cache limit.
- `features` and `entitlements` still come from the bundle until the client adopts the package
  fields added in 1.0.0-rc.1 (after the contract merges).
- A package needing a newer app is ignored until the app updates; the learner keeps current content.

## Alternatives considered
- **Swap content immediately after download**: rejected; a mid-lesson swap can remove the words
  on screen.
- **Download every asset before activation**: simple, but slow on first sync and wasteful for
  learners who never reach later units. Preloading the next two lessons keeps the next session
  offline-ready.
- **Rely on `URLCache`/HTTP caching**: not verifiable, not pinnable, and evicted by the system.
- **Background `URLSession` downloads**: worth it for large media later; packages and MP3s today
  are small enough for foreground requests.
