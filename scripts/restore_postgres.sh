#!/usr/bin/env bash
# PostgreSQL restore helper for Karigor Khoj (takes .dump file path).
set -euo pipefail

if [ $# -lt 1 ]; then
  echo "Usage: $0 <path_to_backup.dump>" >&2
  exit 1
fi

DUMP_FILE="$1"
if [ ! -f "$DUMP_FILE" ]; then
  echo "Error: backup file not found: $DUMP_FILE" >&2
  exit 1
fi

read -r -p "Restore '$DUMP_FILE' into PostgreSQL database? Type YES to continue: " CONFIRM
if [ "$CONFIRM" != "YES" ]; then
  echo "Restore cancelled."
  exit 0
fi

if docker compose -f docker-compose.prod.yml ps db >/dev/null 2>&1; then
  DB_NAME="${DB_NAME:-karigor_khoj}"
  DB_USER="${DB_USER:-karigor_user}"
  docker compose -f docker-compose.prod.yml exec -T db \
    pg_restore -U "$DB_USER" -d "$DB_NAME" --clean --if-exists --no-owner < "$DUMP_FILE"
else
  : "${DATABASE_URL:?Set DATABASE_URL or run via Docker Compose}"
  pg_restore -d "$DATABASE_URL" --clean --if-exists --no-owner "$DUMP_FILE"
fi

echo "Database restore complete."
