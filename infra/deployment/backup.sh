#!/bin/sh
# Owner: Backend stream. Writes one verified backup of the database to /backups.
# Connection: PGHOST, PGUSER, PGPASSWORD, PGDATABASE. BACKUP_KEEP_DAYS removes older ones (0: keep all).
set -eu
umask 077
name="kashir-words-$(date -u +%Y%m%dT%H%M%SZ).dump"
cd /backups
trap 'rm -f "$name.partial"' EXIT
pg_dump --format=custom --no-owner --no-privileges --file="$name.partial"
# A complete archive can be listed; a cut-off one cannot.
pg_restore --list "$name.partial" >/dev/null
mv "$name.partial" "$name"
sha256sum "$name" > "$name.sha256"
# Only after a new backup succeeded, and only files this script wrote.
if [ "${BACKUP_KEEP_DAYS:-0}" -gt 0 ]; then
  find . -maxdepth 1 -type f \( -name 'kashir-words-*.dump' -o -name 'kashir-words-*.dump.sha256' \) -mtime "+$BACKUP_KEEP_DAYS" -delete
fi
echo "backup $name ($(wc -c < "$name" | tr -d ' ') bytes)"
