# ADR-0009: Contract v1 conventions (1.0.0-rc.1)
- Status: Proposed (Backend; merged with `contract/v1-core`)
- Date: 2026-12-16
- Stream: Backend

## Context
Backend B1 finalises the Phase 0 draft contract (ADR-0002) towards the v1.0 freeze at
checkpoint I-1. Studio (S0–S2) has reported gaps, iOS imports V2 learner progress, and the three
test suites need fixtures with stable names.

## Decision
1. **Named bodies.** Every request/response body is a named schema in `components.schemas`;
   fixtures are `contracts/examples/<SchemaName>--<variant>.json`.
2. **Where JSON Schemas live.** `contracts/schemas/` holds only blobs embedded in API bodies
   (exercise `config`, progress `payload`). The manifest and package are API bodies and are
   defined once, in `openapi.yaml` (this narrows ADR-0002's list to avoid two definitions).
3. **Concurrency.** Editable entities carry `revision`; `ETag: "<revision>"`; `If-Match` required
   on `PATCH`/`PUT` (428/412). `PATCH` takes the full input object.
4. **Pagination.** Opaque cursor + `limit` (≤ 200) for growing collections; plain arrays for small
   bounded ones.
5. **Errors.** One `Error` shape with a fixed code list (docs/API_CONTRACT.md §4); field paths in
   bracket notation.
6. **Roles.** `publisher` = "Reviewer / Publisher": verifies written forms, publishes, rolls back,
   reads the audit log. `contentEditor` cannot set `verified`.
7. **Status.** Editors set `draft` or `archived`; only publishing sets `published`.
8. **Progress.** XP is derived server-side from events and the reward configuration. A one-time
   `legacyProgressImported` event carries V2 progress (no personal data). Achievements are
   identified by string keys (`achievementKeys`).
9. **Seed IDs.** ADR-0003 is extended with two UUIDv5 kinds: `unit:<legacy-unit-id>` for learning
   path units and `rewardConfiguration:default` for the reward configuration imported from
   `economy.json`.
10. **Version** `1.0.0-rc.1`; becomes `1.0.0` at I-1 without further breaking changes unless an ADR
    says so.

## Consequences
- Breaking for Studio relative to v0.1: category `PATCH` now needs `If-Match`; learning paths are
  saved per path; `TokenPair`/`AdminUser` gained required fields. Studio requested most of these.
- iOS: `ProgressSnapshot.achievementIds` is now `achievementKeys`; new event type to adopt.
- Backend contract tests can validate every fixture and, from B2, every response.

## Alternatives considered
- Keeping inline response schemas: no stable fixture names; rejected.
- Offset pagination: unstable under concurrent edits; rejected.
- Client-reported XP: trivially inflated and double-counted on retries; rejected.
