# ADR-0005: Learner identity in v1 — anonymous installation, no child accounts
- Status: Proposed (awaiting product-owner confirmation)
- Date: 2026-12-16
- Stream: Coordinator

## Context
Master plan §5.7 and §9: learning must work without an account; child accounts need a
parental-consent design first.

## Decision (proposed)
- v1 has no learner accounts. The app generates a random installation ID (UUIDv4) stored in the
  Keychain and registers it to receive an installation token used only for progress sync.
- No name, email, birth date or device identifiers are collected.
- Admin (Studio) users are the only password-based accounts.
- Child accounts, cross-device sync and parental consent are a later ADR.

## Consequences
Progress is per-installation; reinstalling loses server reconciliation unless a later account
feature links installations.
