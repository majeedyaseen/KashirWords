# ADR-0013: Admin sessions and how the API uses the database
- Status: Proposed
- Date: 2026-12-24
- Stream: Backend

## Context
Backend B2 adds sign-in, roles and content editing. The brief fixes the stack (Vapor, Fluent,
JWT + rotating refresh tokens, Bcrypt) but leaves open how sessions are revoked, how concurrent
edits are kept consistent, and how entities made of many rows are read and written.

## Decision
1. **Access tokens are checked against the database on every admin request** (user active, session
   live, current roles). One indexed query; revocation is immediate instead of up to 15 minutes late.
2. **Bcrypt over SHA-256** of the password, so all of a long password counts.
3. **SQL repositories instead of Fluent models.** Fluent provides connections, transactions and
   migrations. A word is one row plus up to four child tables; each entity is read with one query
   that builds the contract's JSON, and written with set-based statements. B1's schema is already
   plain SQL for the same reason.
4. **Draft changes run one at a time**, by locking the `content_draft_state` row. Duplicate checks
   cannot race, reorders cannot deadlock, and a publish (B3) will see a consistent draft.
5. **Exercise settings are validated by rules in Swift**, compared with `contracts/schemas/` by a
   test, so the server needs no JSON Schema engine (which would pull in swift-syntax).
6. **Rate-limit counters are in memory** until more than one API instance runs.
7. **The seed import only adds what is missing**; it never updates existing rows. The brief says
   "upsert", which would overwrite editors' changes on every start.

## Consequences
- Each admin request costs one extra query. Fine for an internal tool; learner endpoints (B4) can
  decide differently.
- Column names appear in SQL strings, checked by tests against PostgreSQL rather than the compiler.
- Editing throughput is limited to one write at a time, which is far above what editors need.

## Alternatives considered
- Stateless access tokens: simpler, but a dismissed editor could keep writing for 15 minutes.
- Fluent models with eager loading: several queries per word, manual child diffing, and no support
  for the deferrable constraints and generated columns in the schema.
- Table-level or advisory locks: equivalent, but the draft row already exists and is updated anyway.
