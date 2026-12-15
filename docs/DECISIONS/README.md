# Architecture Decision Records

One file per decision: `ADR-NNNN-short-title.md`. Append-only — to change a decision, write a new
ADR that supersedes the old one and set the old one's status to `Superseded by ADR-NNNN`.

Template:

```markdown
# ADR-NNNN: Title
- Status: Proposed | Accepted | Superseded by ADR-XXXX
- Date: YYYY-MM-DD
- Stream: Coordinator | iOS | Backend | Studio
## Context
## Decision
## Consequences
## Alternatives considered
```

| ADR | Title | Status |
|---|---|---|
| 0001 | Monorepo inside the existing KashirWords repository | Accepted |
| 0002 | Contract-first integration through `contracts/` | Accepted |
| 0003 | Deterministic UUIDs for legacy seed content | Accepted |
| 0004 | Kashmiri written forms: Perso-Arabic and Devanagari | Accepted |
| 0005 | Learner identity in v1: anonymous installation, no child accounts | Proposed |
| 0006 | Local S3-compatible storage: RustFS instead of MinIO (Backend) | Proposed |
