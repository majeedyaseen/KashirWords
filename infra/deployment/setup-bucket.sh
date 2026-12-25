#!/bin/sh
# Owner: Backend stream. Applies the storage rules the API relies on. Safe to repeat.
# Used by the local stack and by infra/deployment; runs in the amazon/aws-cli image.
#   S3_BUCKET, STUDIO_ORIGIN   required
#   S3_ENDPOINT                empty for AWS
#   CREATE_BUCKET=1            create the bucket if it does not exist (local stack)
#   PUBLIC_READ=0              do not open the published prefixes (when only a CDN may read the bucket)
#   VERSIONING=1               keep replaced and deleted objects (production)
set -eu
: "${S3_BUCKET:?}" "${STUDIO_ORIGIN:?}"
s3api() { if [ -n "${S3_ENDPOINT:-}" ]; then aws --endpoint-url "$S3_ENDPOINT" s3api "$@"; else aws s3api "$@"; fi; }

if ! s3api head-bucket --bucket "$S3_BUCKET" 2>/dev/null; then
  [ "${CREATE_BUCKET:-0}" = 1 ] || { echo "bucket $S3_BUCKET does not exist or cannot be reached" >&2; exit 1; }
  s3api create-bucket --bucket "$S3_BUCKET" >/dev/null
fi

# Anyone may download published files by address. uploads/ (not verified) stays private, and nothing can be listed.
if [ "${PUBLIC_READ:-1}" = 1 ]; then
  arn="arn:aws:s3:::$S3_BUCKET"
  s3api put-bucket-policy --bucket "$S3_BUCKET" --policy '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":"*","Action":["s3:GetObject"],"Resource":["'"$arn"'/assets/*","'"$arn"'/packages/*","'"$arn"'/manifests/*"]}]}'
fi

# Studio pages may PUT to the signed upload URLs.
s3api put-bucket-cors --bucket "$S3_BUCKET" --cors-configuration '{"CORSRules":[{"AllowedOrigins":["'"$STUDIO_ORIGIN"'"],"AllowedMethods":["PUT","GET","HEAD"],"AllowedHeaders":["content-type","x-amz-checksum-sha256"],"MaxAgeSeconds":3000}]}'

# Uploads that were never completed disappear.
s3api put-bucket-lifecycle-configuration --bucket "$S3_BUCKET" --lifecycle-configuration '{"Rules":[{"ID":"abandoned-uploads","Status":"Enabled","Filter":{"Prefix":"uploads/"},"Expiration":{"Days":2},"NoncurrentVersionExpiration":{"NoncurrentDays":2}}]}' >/dev/null

if [ "${VERSIONING:-0}" = 1 ]; then
  s3api put-bucket-versioning --bucket "$S3_BUCKET" --versioning-configuration Status=Enabled
fi
echo "bucket $S3_BUCKET ready"
