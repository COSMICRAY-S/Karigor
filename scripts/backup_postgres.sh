#!/usr/bin/env bash
# Non-destructive PostgreSQL backup script for Karigor Khoj.
set -euo pipefail

BACKUP_DIR="${1:-./backups}"
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
mkdir -p "$BACKUP_DIR"

OUT_FILE="$BACKUP_DIR/karigor_khoj_${TIMESTAMP}.dump"

if docker compose -f docker-compose.prod.yml ps db >/dev/null 2>&1; then
  DB_NAME="${DB_NAME:-karigor_khoj}"
  DB_USER="${DB_USER:-karigor_user}"
  docker compose -f docker-compose.prod.yml exec -T db \
    pg_dump -U "$DB_USER" -d "$DB_NAME" -Fc > "$OUT_FILE"
else
  : "${DATABASE_URL:?Set DATABASE_URL or run via Docker Compose}"
  pg_dump "$DATABASE_URL" -Fc -f "$OUT_FILE"
fi

echo "Backup created cleanly at: $OUT_FILE"
