# ADR-0002: Contract-first integration through `contracts/`
- Status: Accepted
- Date: 2026-12-16
- Stream: Coordinator

## Context
Three sessions build the backend, Studio and iOS app in parallel. Without a single contract they
will define incompatible models.

## Decision
- `contracts/openapi.yaml` (OpenAPI 3.1) is the only definition of the HTTP API.
- `contracts/schemas/` holds JSON Schemas for versioned JSON blobs (exercise configuration,
  progress events, content package manifest).
- `contracts/examples/` holds golden fixtures used by all three test suites.
- Backend owns finalising v1.0 of the contract; all changes go through `contract/<topic>` branches
  that touch only `contracts/**` and `docs/API_CONTRACT.md`, merged before dependent code.
- Studio generates TypeScript types from the OpenAPI file (`openapi-typescript`).
- iOS uses hand-written `Codable` models (or `swift-openapi-generator` if the iOS stream records
  an ADR) and must decode every fixture in `contracts/examples/` in its tests.
- Backend tests assert real responses validate against the OpenAPI schemas.

## Consequences
Contract changes are slower but explicit; drift is caught by tests in all three products.
