#!/usr/bin/env bash
set -euo pipefail

mkdir -p /app/staticfiles /app/media /app/logs

echo "Running Django database migrations..."
python manage.py migrate --noinput

echo "Collecting Django static files..."
python manage.py collectstatic --noinput

WORKERS="${ASGI_WORKERS:-1}"
echo "Starting Daphne ASGI server on 0.0.0.0:8000..."
exec daphne -b 0.0.0.0 -p 8000 --proxy-headers config.asgi:application
