# ADR-0006: Local S3-compatible storage — RustFS instead of MinIO
- Status: Proposed (Backend; awaiting user review)
- Date: 2026-12-16
- Stream: Backend

## Context
The master plan (§2) requires S3-compatible object storage; the Backend brief (§2) and
`PROJECT_ORGANISATION.md` (§1, §5.3) name **MinIO** for local development. While building B0 the
`minio/minio` and `minio/mc` images could not be pulled: Docker Hub reports both repositories as
not found, and `quay.io/minio/*` requires authentication. MinIO no longer publishes freely
pullable container images, so a one-command local stack cannot depend on it.

## Decision
- The local stack (`infra/local-development/docker-compose.yml`) uses **RustFS 1.0.7**
  (`rustfs/rustfs`, Apache-2.0), an S3-compatible server, as service `storage`, on the same ports
  as before: S3 API `9000`, web console `9001`.
- The bucket is created by a one-shot container running the official **AWS CLI**
  (`amazon/aws-cli:2.44.0`), so bucket set-up uses only standard S3 calls.
- The API depends only on the S3 protocol (Soto S3 from B3), never on RustFS- or MinIO-specific
  APIs. B0's readiness probe uses RustFS's `GET /health`; B3 replaces it with a signed
  `HeadBucket`.
- Images are pinned to exact versions for reproducibility.
- Production storage remains an open product-owner choice (managed S3-compatible service,
  master plan §2); nothing here is production storage.

## Consequences
- Every reference to MinIO in coordinator-owned docs (`PROJECT_ORGANISATION.md`, the briefs)
  should read "S3-compatible storage (RustFS locally)"; requested in the B0 report, not edited here.
- Studio/iOS see no difference: they only ever receive presigned URLs on `localhost:9000`.
- RustFS is younger than MinIO; if it misbehaves, SeaweedFS (`chrislusf/seaweedfs`) or Garage
  are drop-in alternatives because only standard S3 calls are used.

## Alternatives considered
- **MinIO from a source build or authenticated registry**: adds build time or credentials to the
  one-command stack.
- **SeaweedFS**: mature, but its S3 gateway needs extra configuration for credentials and has a
  different port layout.
- **LocalStack S3**: emulator, not a real storage server; weaker fidelity for presigned uploads.
