#!/usr/bin/env bash
# Owner: Backend stream. Smoke test against a running local stack.
# Usage: infra/local-development/smoke.sh [base-url]   (default http://localhost:8080)
set -euo pipefail

BASE="${1:-http://localhost:8080}"
fail=0

check() {
  local name="$1" path="$2" expected="$3"
  local status
  status="$(curl -s -o /tmp/kw-smoke-body -w '%{http_code}' "$BASE$path" || echo 000)"
  if [[ "$status" == "$expected" ]]; then
    echo "PASS  $name  $path -> $status  $(head -c 300 /tmp/kw-smoke-body)"
  else
    echo "FAIL  $name  $path -> $status (expected $expected)  $(head -c 300 /tmp/kw-smoke-body)"
    fail=1
  fi
}

check live    /v1/health/live  200
check ready   /v1/health/ready 200
check unknown /v1/nope         404
check admin   /v1/admin/words  401
check content /v1/content/manifest 200

# The published package downloads from storage and has the hash the manifest promises.
read -r url sha < <(python3 -c 'import json; m = json.load(open("/tmp/kw-smoke-body")); print(m["packageUrl"], m["packageSha256"])' 2>/dev/null || echo "- -")
if [[ "$(curl -sf "$url" | shasum -a 256 | cut -d' ' -f1)" == "$sha" ]]; then echo "PASS  package download and hash"; else echo "FAIL  package download and hash ($url)"; fail=1; fi

rid="$(curl -s -D - -o /dev/null -H 'X-Request-ID: smoke-test-1' "$BASE/v1/health/live" | tr -d '\r' | awk -F': ' 'tolower($1)=="x-request-id"{print $2}')"
if [[ "$rid" == "smoke-test-1" ]]; then echo "PASS  request-id echo"; else echo "FAIL  request-id echo (got '$rid')"; fail=1; fi

exit "$fail"
