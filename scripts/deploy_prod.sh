#!/usr/bin/env bash
# Safe provider-neutral production deployment helper using Docker Compose.
set -euo pipefail

if [ ! -f karigor_backend/.env ]; then
  echo "Error: karigor_backend/.env is missing. Copy karigor_backend/.env.production.example first." >&2
  exit 1
fi

echo "Running Django pre-deploy check..."
(
  cd karigor_backend
  python3 manage.py check --deploy || true
)

echo "Building and starting production containers (PostgreSQL, Redis, Daphne ASGI, Caddy HTTPS)..."
docker compose -f docker-compose.prod.yml build
docker compose -f docker-compose.prod.yml up -d
docker compose -f docker-compose.prod.yml ps
