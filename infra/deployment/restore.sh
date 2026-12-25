#!/bin/sh
# Owner: Backend stream. Restores a backup into a NEW database; existing databases are never changed.
#   restore.sh kashir-words-….dump new_database_name
set -eu
file="/backups/$(basename "${1:?backup file name}")"
target="${2:?name of the new database}"
cd /backups
sha256sum -c "$(basename "$file").sha256"
# Fails if the database exists.
createdb --maintenance-db=postgres "$target"
if ! pg_restore --exit-on-error --single-transaction --no-owner --no-privileges --dbname="$target" "$file"; then
  dropdb --maintenance-db=postgres "$target"
  echo "restore failed; $target was removed" >&2
  exit 1
fi
echo "restored into $target"
