# ADR-0003: Deterministic UUIDs for legacy seed content
- Status: Accepted
- Date: 2026-12-16
- Stream: Coordinator

## Context
Legacy content uses slug IDs (`vegetables.brinjal`, `vegetables-1`, `vegetables`). The master
plan requires stable UUIDs and forbids using spelling as an identifier. The backend (database
seed) and iOS (bundled first-install package) both need the same IDs for the same 61 words,
6 categories and 12 lessons — otherwise progress recorded offline cannot be reconciled.

## Decision
- Seed IDs are **UUIDv5** (RFC 9562, SHA-1 name-based) using the namespace
  `90626f4a-f67a-45bd-aac6-bec0b6a517c2` and the name `"<kind>:<legacy-id>"`, where kind is
  `word`, `category`, `lesson`, `course` or `asset`. Example: `uuid5(NS, "word:vegetables.brinjal")`.
  Asset names use the legacy audio path: `asset:SoundResource/Vegetables/brinjal.mp3`.
- The legacy slug is kept as `legacyKey` (read-only metadata), never as the identity.
- Content created later in Studio gets random UUIDv4 IDs.
- The canonical seed package is generated once into `contracts/seed/` by a script, owned by the
  Backend stream (Backend M2), and reviewed against `docs/CONTENT_INVENTORY.md` (61 words,
  61 MP3s, byte-identical checksums). iOS bundles that package; it does not regenerate IDs.

## Consequences
Both streams can compute the same IDs independently in tests, and either can verify the other.
