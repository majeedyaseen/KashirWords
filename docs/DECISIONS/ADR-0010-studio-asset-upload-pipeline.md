# ADR-0010: Studio asset upload pipeline

- Status: Proposed (Studio stream, milestone S3)
- Date: 2026-12-16
- Related: master plan §5.5, §6.3, §6.4; `docs/BACKEND_IMPLEMENTATION.md` (assets); ADR-0007

## Context

Editors upload pronunciation MP3s and images. The contract (v0.1) defines a three-step flow:
`POST /admin/assets/upload-intents` → client PUTs the file to a presigned URL → `POST
/admin/assets/{id}/complete`, where the server verifies size, SHA-256 and magic bytes. Studio keeps
API tokens in httpOnly cookies on its server (ADR-0007), so the browser cannot call the API.

## Decision

1. **Bytes go browser → object storage directly.** Studio's server never proxies file contents.
   Steps 1 and 3 are Server Actions (they carry the editor's token); step 2 is an `XMLHttpRequest`
   PUT from the browser to the presigned URL (XHR for upload progress). Only the presigned URL —
   a short-lived, single-object capability — reaches the browser. Requires CORS on the bucket for
   the Studio origin (cross-stream request).
2. **The browser inspects first, the server decides.** Before requesting an intent, the browser
   reads the file: real type from magic bytes (never the extension or `File.type`), size
   (≤ 5,000,000 bytes), image dimensions (≤ 4096 px/side) and SHA-256 (`crypto.subtle`). This is
   early feedback only; `complete` is authoritative and its `failureReasons` are shown verbatim
   (mapped to plain language when the code is known).
3. **Replace = new version.** Replacing sends `replacesAssetId`; the word then references the new
   asset id. Studio never offers in-place overwrite.
4. **Attachment happens on word save.** An uploaded asset is attached by saving the word
   (`audioAssetId`, `imageAssetIds`, `primaryImageAssetId` with `If-Match`), so uploads obey the
   same conflict rules as every other edit; the UI marks unsaved attachments.
5. **Mock mode** (opt-in, ADR-0007): `app/api/mock-storage/[id]` stands in for presigned storage
   (404 in live mode, one-time token per intent, in-memory), and the mock `complete` really
   re-checks the stored bytes, so checksum failures are testable end to end. Mock upload URLs are
   relative, unlike the contract's absolute URIs.

## Consequences

- Large files never hit the Next.js server or Server Action body limits.
- Alt text cannot be set until the contract adds it (requested on `contract/asset-metadata`:
  `altText` on upload intents and `PATCH /admin/assets/{id}`); Studio shows it read-only meanwhile.
- Without `GET /admin/assets/{id}` the word editor filters `GET /admin/assets`; fine for the
  current library size, to be replaced when the contract change lands.
- Uploaded-but-never-attached assets can exist (e.g. editor abandons the form). Cleanup is a
  backend policy question.
