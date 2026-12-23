#!/usr/bin/env bash
# Owner: Backend stream. Runs every test, split into groups that run at the same time, each on its
# own disposable database in the local Docker stack. Same tests as scripts/ci.sh, faster.
set -uo pipefail
cd "$(dirname "$0")/.."
base="${TEST_DATABASE_BASE:-postgres://kashir:kashir@localhost:5432}"
container="${POSTGRES_CONTAINER:-kashir-words-postgres-1}"
if ! build="$(swift build --build-tests 2>&1)"; then echo "$build" | grep -aE 'error' ; exit 1; fi

logs="$(mktemp -d)"
pids=()
run() { # name, database, swift test arguments…
  local name="$1" database="$2"; shift 2
  docker exec "$container" createdb -U kashir "$database" 2>/dev/null || true
  TEST_DATABASE_URL="$base/$database?sslmode=disable" swift test --skip-build --ignore-lock "$@" >"$logs/$name" 2>&1 &
  pids+=("$!")
}
# The last group is "everything else", so a new suite cannot be left out.
run auth kashir_words_2_test --filter 'AuthTests|PermissionTests|UserTests'
run words kashir_words_3_test --filter 'DatabaseTests/WordTests'
run content kashir_words_4_test --filter 'CategoryTests|LessonTests|SeedTests'
run rest kashir_words_test --skip 'AuthTests|PermissionTests|UserTests|DatabaseTests/WordTests|CategoryTests|LessonTests|SeedTests'

failed=0
for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
for log in "$logs"/*; do
  echo "== $(basename "$log")"
  grep -aE '✘|Test run with|error:|[Ss]kipped' "$log" | sort -u
done
exit "$failed"
