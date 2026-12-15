# contracts/examples — golden fixtures

One file per example: `<SchemaName>--<variant>.json`, where `SchemaName` is a schema in
`openapi.yaml` → `components.schemas`. Every request and response body schema has at least one.

All three test suites use these files:

- **Backend** validates each file against its schema (and embedded `config` / `payload` blobs
  against `../schemas/`) in `services/api/Tests/ContractTests`.
- **iOS** decodes every file its models cover.
- **Studio** builds its mock mode from them.

## Where the values come from

- Kashmiri and English content is copied verbatim from the legacy files listed in
  `docs/CONTENT_INVENTORY.md` (romanised forms with `verificationStatus: "legacy"`, English
  translations, legacy visuals, unit and lesson titles). Nothing is invented.
- Seed IDs are the real ADR-0003 UUIDv5 values (`uuid5(NS, "<kind>:<legacy-id>")`), using the
  kinds in ADR-0003 plus `unit` and `rewardConfiguration` (ADR-0009). Audio `byteSize` and
  `sha256` are those of the real MP3 files, so fixtures double as a check of the seed.
- `RewardConfiguration--default`, `FeatureFlags--legacy` and `EntitlementConfiguration--legacy`
  carry the legacy `economy.json`, `features.json` and `entitlements.json` values.
- **Illustrative only:** lesson `exerciseSequence` values. The legacy curriculum records only an
  `exerciseCount` per lesson; how the seed turns that into a sequence is decided in Backend B2.
  Example users, tokens, request IDs, event IDs, hashes of non-seed data and passwords are
  placeholders — none is a real credential.
