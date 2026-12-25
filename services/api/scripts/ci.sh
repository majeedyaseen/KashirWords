#!/usr/bin/env bash
# Owner: Backend stream. CI entry point: build and test the API.
# Set TEST_DATABASE_URL to also run the PostgreSQL integration tests, e.g.
#   TEST_DATABASE_URL=postgres://kashir:kashir@localhost:5432/kashir_words_test?sslmode=disable
set -euo pipefail
cd "$(dirname "$0")/.."

swift --version
swift build --build-tests
swift test --skip-build
