# Migrations

Owner: Backend stream.

Fluent migrations live next to their domain module, in
`Sources/App/Modules/<Module>/Migrations/` (the foundation one in `Sources/App/Shared/Database/`),
and are registered in order in `AppMigrations.all` (`Sources/App/configure.swift`). Each is plain
PostgreSQL DDL through the `SQLMigration` helper and runs in one transaction. This folder exists to match the layout
in `docs/MASTER_BUILD_PLAN.md` §3 and points here.

| # | Migration | Module |
|---|---|---|
| 001 | `v1.001-foundation` | Shared/Database |
| 002 | `v1.002-identity` | Users |
| 003 | `v1.003-assets` | Assets |
| 004 | `v1.004-lexicon` | Lexicon |
| 005 | `v1.005-reward-configuration` | RewardConfiguration |
| 006 | `v1.006-learning-content` | Lessons |
| 007 | `v1.007-configuration` | FeatureConfiguration |
| 008 | `v1.008-content-publishing` | ContentPublishing |
| 009 | `v1.009-achievements` | Achievements |
| 010 | `v1.010-progress` | Progress |
| 011 | `v1.011-audit-log` | AuditLog |

Never edit or reorder a released migration; append a new one. Schema: `docs/DATA_MODEL.md`.

```bash
swift run App migrate --yes            # apply
swift run App migrate --revert --yes   # revert the last batch
```
