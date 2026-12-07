#!/usr/bin/env bash
# Automated setup script for Karigor Khoj (Linux / macOS).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKEND_DIR="$ROOT_DIR/karigor_backend"
FRONTEND_DIR="$ROOT_DIR/karigor_khoj"
VENV_DIR="$BACKEND_DIR/venv"
VENV_PYTHON="$VENV_DIR/bin/python"

echo "=== Karigor Khoj Automated Setup (Linux/macOS) ==="

# 1. Verify Python
if ! command -v python3 >/dev/null 2>&1; then
  echo "Error: python3 is required but not found on PATH." >&2
  exit 1
fi

# 2. Create virtual environment if missing
if [ ! -x "$VENV_PYTHON" ]; then
  echo "[1/6] Creating Python virtual environment..."
  python3 -m venv "$VENV_DIR"
else
  echo "[1/6] Python virtual environment already exists."
fi

# 3. Install Python dependencies (skip network if already satisfied)
if ! "$VENV_PYTHON" -c "import django, rest_framework, rest_framework_simplejwt, corsheaders, django_filters, psycopg, dotenv, PIL, drf_spectacular, google.genai, channels, daphne" >/dev/null 2>&1; then
  echo "[2/6] Installing backend dependencies..."
  "$VENV_PYTHON" -m pip install -r "$BACKEND_DIR/requirements.txt" --quiet
else
  echo "[2/6] Backend dependencies already installed."
fi

# 4. Ensure karigor_backend/.env exists with a generated DJANGO_SECRET_KEY
ENV_FILE="$BACKEND_DIR/.env"
ENV_EXAMPLE="$BACKEND_DIR/.env.example"

if [ ! -f "$ENV_FILE" ]; then
  echo "[3/6] Creating karigor_backend/.env from template..."
  GEN_KEY="$("$VENV_PYTHON" -c "import secrets; print(secrets.token_urlsafe(50))")"
  cp "$ENV_EXAMPLE" "$ENV_FILE"
  "$VENV_PYTHON" -c "
from pathlib import Path
p = Path('$ENV_FILE')
text = p.read_text()
text = text.replace('replace_with_a_long_random_secret_key', '$GEN_KEY')
text = text.replace('replace_with_a_strong_random_secret_key', '$GEN_KEY')
text = text.replace('\nDB_ENGINE=postgresql', '\n# DB_ENGINE=postgresql')
p.write_text(text)
"
else
  if ! grep -q '^DJANGO_SECRET_KEY=' "$ENV_FILE"; then
    echo "[3/6] Appending generated DJANGO_SECRET_KEY to existing .env..."
    GEN_KEY="$("$VENV_PYTHON" -c "import secrets; print(secrets.token_urlsafe(50))")"
    printf "\nDJANGO_SECRET_KEY=%s\n" "$GEN_KEY" >> "$ENV_FILE"
  fi
  "$VENV_PYTHON" -c "
from pathlib import Path
p = Path('$ENV_FILE')
text = p.read_text()
defaults = [
    ('DJANGO_DEBUG', 'DJANGO_DEBUG=True'),
    ('DJANGO_ALLOWED_HOSTS', 'DJANGO_ALLOWED_HOSTS=localhost,127.0.0.1,10.0.2.2,*'),
    ('GEMINI_API_KEY', 'GEMINI_API_KEY='),
    ('GEMINI_MODEL', 'GEMINI_MODEL=gemini-3.5-flash-lite'),
    ('GEMINI_TIMEOUT_MS', 'GEMINI_TIMEOUT_MS=15000'),
    ('AI_RATE_LIMIT_PER_MINUTE', 'AI_RATE_LIMIT_PER_MINUTE=20'),
]
added = []
existing_keys = {line.split('=', 1)[0].strip() for line in text.splitlines() if '=' in line and not line.lstrip().startswith('#')}
for key, line in defaults:
    if key not in existing_keys:
        added.append(line)
if added:
    suffix = '' if text.endswith('\n') or not text else '\n'
    p.write_text(text + suffix + '\n'.join(added) + '\n')
    print('[3/6] Added missing default Django/Gemini keys to existing .env.')
else:
    print('[3/6] karigor_backend/.env already configured.')
"
fi

# 5. Optional PostgreSQL DB creation if DB_ENGINE=postgresql is active
if grep -q '^DB_ENGINE=postgresql' "$ENV_FILE" && command -v psql >/dev/null 2>&1; then
  echo "[4/6] Checking PostgreSQL database karigor_khoj..."
  if [ "$(psql -U postgres -tAc "SELECT 1 FROM pg_database WHERE datname='karigor_khoj'" 2>/dev/null || true)" != "1" ]; then
    psql -U postgres -c "CREATE DATABASE karigor_khoj;" 2>/dev/null || true
  fi
else
  echo "[4/6] Using configured database (SQLite dev default unless DB_ENGINE=postgresql)."
fi

# 6. Run Django system check, migrations, and backend tests
echo "[5/6] Running Django checks, migrations, and tests..."
(
  cd "$BACKEND_DIR"
  "$VENV_PYTHON" manage.py check
  "$VENV_PYTHON" manage.py makemigrations --check --dry-run
  "$VENV_PYTHON" manage.py migrate
  "$VENV_PYTHON" manage.py test
)

# 7. Flutter dependencies (if Flutter SDK is installed)
if command -v flutter >/dev/null 2>&1; then
  echo "[6/6] Running flutter pub get..."
  (
    cd "$FRONTEND_DIR"
    flutter pub get
  )
else
  echo "[6/6] Flutter SDK not found on PATH; skipped flutter pub get."
fi

echo "=== Setup complete! Start ASGI server (HTTP + WebSockets) with: cd karigor_backend && ./venv/bin/daphne -b 0.0.0.0 -p 8000 config.asgi:application ==="
