# Migrations

Owner: Backend stream.

Fluent migrations live next to their domain module, in
`Sources/App/Modules/<Module>/Migrations/`, and are registered in order in
`registerMigrations(_:)` (`Sources/App/configure.swift`). This folder exists to match the layout
in `docs/MASTER_BUILD_PLAN.md` §3 and points here.

B0 registers no migrations. Core tables arrive in B1 and are documented in `docs/DATA_MODEL.md`.

```bash
swift run App migrate --yes            # apply
swift run App migrate --revert --yes   # revert the last batch
```
