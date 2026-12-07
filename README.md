# Karigor Khoj (কারিগর খোঁজ)

**Karigor Khoj** is a full-stack local home-service marketplace connecting **Service Seekers** with skilled local service providers (**Karigors**) across Bangladesh through location-aware discovery, structured service-request bidding and bookings, persistent real-time messaging, server-side Google Gemini AI triage, and reactive Bangla/English localization.

---

## Main Features

- **Authentication, OTP & Device Trust (`accounts`)**:
  - Email + password registration with 6-digit hashed OTP email verification (`/api/auth/register`, `/api/auth/verify-email`, `/api/auth/resend-otp`).
  - JWT authentication (`SimpleJWT` access + rotating blacklisted refresh tokens) with device registration & OTP verification on new/untrusted devices (`/api/auth/verify-device`, `/api/devices/`).
  - OTP-verified password reset, 5-failure persistent OTP attempt lockout, session restoration (`/api/auth/me`), and shared-account Seeker/Karigor role switching (`/api/auth/switch-role`).
- **Profiles, Media & Marketplace (`profiles`)**:
  - Separate `SeekerProfile` and `KarigorProfile` on a shared `User` account, online/offline toggle, bilingual categories & skills, and avatar + portfolio photo uploads (`Pillow`-validated size, extension, and image integrity).
  - Public Karigor marketplace (`/api/providers`) with search, category/skill filters, Bangladesh administrative/GPS location filtering, rating/rate/experience sorting, and Haversine distance calculation.
- **Service Requests, Bidding & Concurrency-Safe Bookings (`bookings`)**:
  - Full `ServiceRequest` lifecycle (`open` → `pending` → `booked` → `in_progress` → `completed` / `cancelled`) with photo uploads, edit/cancel/archive/delete, and Karigor job applications (`/api/service-applications/`).
  - Atomic Karigor acceptance (`transaction.atomic()`, `select_for_update()`, conditional update, and DB constraint `uniq_sr_single_accepted_app`) preventing double-booking race conditions, plus direct `BookingRequest` workflows and verified `Review` ratings.
- **Persistent Messaging (`messaging` + `notifications`)**:
  - Private participant-scoped 1-on-1 conversations linked to service requests/bookings, duplicate-conversation prevention, server timestamps, unread counts, pagination (`before_id` & `page`/`page_size`), and DB-backed notifications.
  - Real-time WebSockets (`/ws/conversations/<id>/`, `/ws/inbox/`) via Django Channels + ASGI Daphne with automatic incremental HTTP polling fallback (`?after_id=`).
- **Server-Side Google Gemini AI Assistant (`ai_assistant`)**:
  - Backend-only `google-genai` integration (`GEMINI_API_KEY` stored only in `karigor_backend/.env`), multi-turn persistent AI conversations (`AIConversation`, `AIMessage`), per-minute rate limiting, trade detection, safety tips, live provider recommendations, and EN/BN support.
- **Bangladesh Location Management & Privacy**:
  - Complete offline + backend hierarchy covering all **8 Divisions**, **64 Districts**, and **Upazilas / Metropolitan Thanas** (`Division → District → Upazila → Area → Optional Detailed Address`).
  - User-triggered **Auto Detect Location** (`geolocator` + backend OpenStreetMap Nominatim + device `geocoding` + offline centroid fallback) with confirmation modal before saving, privacy address masking before booking acceptance, and `POST /api/locations/clear-gps/`.
- **Bangla / English Localization & Responsive UI (`karigor_khoj`)**:
  - Instant EN/BN switching via centralized `LanguageProvider`, `translations_en.dart`, `translations_bn.dart`, and backend `preferred_language` cross-device sync, while preserving user-generated content untouched.
  - Design system tokens (`AppTheme`, `AppColors`, `AppSpacing`, `AppRadius`, `AppTextStyles`), shared cards/states (`app_components.dart`), and adaptive 6-destination shells (`NavigationBar` + `NavigationDrawer` on `< 720dp` phones, `NavigationRail` on `>= 720dp` tablets/desktop).

---

## Technology Stack

- **Frontend:** Flutter (Dart, Material 3), `provider`, `http`, `web_socket_channel`, `flutter_secure_storage`, `shared_preferences`, `cached_network_image`, `image_picker`, `geolocator`, `geocoding`, `flutter_localizations`, `intl`
- **Backend:** Django 5, Django REST Framework, `djangorestframework-simplejwt` (with `token_blacklist`), `django-channels`, `daphne`, `channels-redis`, `django-cors-headers`, `django-filter`, `drf-spectacular`, `Pillow`, `google-genai`, `python-dotenv`, `psycopg[binary]`
- **Database & Cache:** SQLite (`db.sqlite3`) for local dev / PostgreSQL 16 (`psycopg`) + Redis 7 (`channels-redis`) for production

---

## Architecture

- **Local Development:** Flutter app connects over local HTTP/WS (`10.0.2.2:8000` on Android Emulator or `localhost:8000` on Desktop/Web) to Daphne ASGI + SQLite (`db.sqlite3`) + `InMemoryChannelLayer` + console email OTP delivery.
- **Production Architecture (`docker-compose.prod.yml`):**
  1. **HTTPS/WSS Reverse Proxy (`deploy/Caddyfile` or `deploy/nginx.conf`)**: Terminates TLS 1.2/1.3, forwards `X-Forwarded-Proto` & WebSocket `Upgrade` / `Connection` headers, serves `/static/` and `/media/` from persistent volumes with directory browsing disabled.
  2. **Django ASGI (`karigor_backend/Dockerfile` + `daphne`)**: Serves REST APIs (`/api/*`), `/api/health/` readiness probe, and Channels WebSockets (`/ws/*`) on an internal-only Docker bridge network.
  3. **PostgreSQL 16 + Redis 7**: Internal-only containers (`db`, `redis`, no public ports exposed) with persistent volumes (`postgres_data`, `redis_data`).
- **Note:** Legacy prototype Express files (`server.js`, `db.js`, `routes/`, `package.json`) remain unused in `karigor_backend/` for historical reference only; the active stack is exclusively **Flutter + Django REST Framework**.

---

## Project Folder Structure

```text
32Project/
├── karigor_backend/              # Django 5 + DRF + Channels backend
│   ├── accounts/                 # Custom User, EmailOTP, DeviceRegistration, JWT & OTP flows
│   ├── ai_assistant/             # Gemini AI integration, AIConversation & AIMessage
│   ├── bookings/                 # ServiceRequest, ServiceApplication, BookingRequest, Booking, Review
│   ├── config/                   # settings.py, urls.py (/api/health/), asgi.py, wsgi.py
│   ├── core/                     # Permissions, pagination, exception handler, image/geo utils
│   ├── messaging/                # Conversation, Message, Channels consumers & WebSocket JWT middleware
│   ├── notifications/            # Persistent in-app notifications API
│   ├── profiles/                 # Categories, skills, Seeker/Karigor profiles, BD locations & media
│   ├── Dockerfile                # Production non-root ASGI Daphne container
│   ├── docker-entrypoint.sh      # Runs migrate, collectstatic, and Daphne ASGI
│   ├── requirements.txt          # Base backend dependencies
│   ├── requirements-prod.txt     # Base + channels-redis for production
│   ├── .env.example              # Local dev env template
│   └── .env.production.example   # Production env template (placeholders only)
├── karigor_khoj/                 # Flutter mobile/desktop/web application
│   ├── android/                  # Gradle Kotlin DSL release signing + HTTPS-only release manifest
│   ├── lib/                      # data, l10n, models, screens, services, theme, widgets
│   ├── test/                     # Unit, widget, responsive & loopback HTTP integration tests
│   └── pubspec.yaml
├── deploy/
│   ├── Caddyfile                 # HTTPS + WSS + static/media Caddy config
│   └── nginx.conf                # Provider-neutral Nginx HTTPS/WSS alternative
├── scripts/
│   ├── deploy_prod.sh            # Pre-deploy check + Docker Compose build/up helper
│   ├── backup_postgres.sh        # Non-destructive pg_dump -Fc backup helper
│   └── restore_postgres.sh       # Interactive pg_restore helper
├── docker-compose.prod.yml       # PostgreSQL, Redis, Daphne ASGI & Caddy stack
├── setup.ps1 / setup.sh          # Automated local Windows / Linux/macOS setup
├── README.md
└── ZMANUAL.md                    # Unavoidable manual setup & operations guide
```

---

## Local Development Setup

### Automated One-Command Setup
- **Windows (PowerShell):** `.\setup.ps1`
- **Linux / macOS:** `chmod +x setup.sh && ./setup.sh`

### Manual Local Run
> **Use Django/Daphne for the Flutter app.** The legacy `karigor_backend/server.js` Express prototype (default port 3000) is not the DRF API and does not implement the current Flutter auth contract. Confirm the Django service is reachable at `http://localhost:8000/api/health/` and reports `"database": "ok"` before testing authentication.

1. **Start Django ASGI (HTTP + WebSockets):**
   ```powershell
   cd karigor_backend
   .\venv\Scripts\daphne.exe -b 0.0.0.0 -p 8000 config.asgi:application
   ```
2. **Run Flutter (Debug):**
   ```powershell
   cd karigor_khoj
   flutter pub get
   flutter run
   ```
   *(Android Emulator uses `http://10.0.2.2:8000/api`; physical phones on LAN pass `--dart-define=API_BASE_URL=http://YOUR_PC_LAN_IP:8000/api`.)*

---

## Production Architecture & Backend Deployment

1. Prepare `karigor_backend/.env` from `karigor_backend/.env.production.example` on your server (generate a 64-char secret with `python -c "import secrets; print(secrets.token_urlsafe(64))"`).
2. Run pre-flight checks:
   ```bash
   cd karigor_backend
   python manage.py check --deploy
   python manage.py migrate
   python manage.py collectstatic --noinput
   ```
3. Launch via Docker Compose (provider-neutral VPS / VM):
   ```bash
   export API_DOMAIN=api.yourdomain.com
   export DB_NAME=karigor_khoj DB_USER=karigor_user DB_PASSWORD="STRONG_PASSWORD"
   ./scripts/deploy_prod.sh
   ```
   Or deploy natively behind Nginx (`deploy/nginx.conf`) running Daphne (`daphne -b 127.0.0.1 -p 8000 --proxy-headers config.asgi:application`).
4. Health & logs:
   - Readiness check: `GET https://api.yourdomain.com/api/health/` → `{"status": "ok", "database": "ok", "version": "2.0"}`.
   - Rotating logs: `karigor_backend/logs/karigor.log` (or `logs_data` Docker volume) + `docker compose -f docker-compose.prod.yml logs -f backend`.

---

## PostgreSQL & Redis Configuration

- **PostgreSQL (`DB_ENGINE=postgresql`, `DATABASE_URL=...`, `CONN_HEALTH_CHECKS=True`, optional `DB_SSLMODE=require`):** Safe incremental migrations via `python manage.py migrate`. Never delete or reset production databases.
- **Redis (`REDIS_URL=redis://redis:6379/0`):** Automatically activates `channels_redis.core.RedisChannelLayer` in `config/settings.py` so WebSocket chat and inbox events fan out across multiple ASGI workers. Keep Redis and PostgreSQL bound exclusively to internal private networks (never public ports).

---

## Environment Variables (`karigor_backend/.env`)

| Variable | Purpose | Production Requirement |
|---|---|---|
| `DJANGO_SECRET_KEY` | Cryptographic signing key | 50+ random chars (never commit) |
| `DJANGO_DEBUG` | Debug toggle | `False` |
| `DJANGO_ALLOWED_HOSTS` | Comma-separated hostnames | Exact domain(s), never `*` |
| `CORS_ALLOWED_ORIGINS` | Allowed browser origins | Exact `https://...` origin(s) |
| `DJANGO_CSRF_TRUSTED_ORIGINS` | Trusted HTTPS origins | Exact `https://...` origin(s) |
| `DJANGO_SECURE_SSL_REDIRECT`, `DJANGO_SESSION_COOKIE_SECURE`, `DJANGO_CSRF_COOKIE_SECURE`, `DJANGO_SECURE_HSTS_SECONDS` | HTTPS & cookie security | `True` / `31536000` (after HTTPS verified) |
| `DB_ENGINE`, `DATABASE_URL` | PostgreSQL connection | `postgresql` + strong credentials |
| `REDIS_URL` | Channels Redis backend | `redis://redis:6379/0` |
| `EMAIL_HOST`, `EMAIL_PORT`, `EMAIL_USE_TLS`, `EMAIL_HOST_USER`, `EMAIL_HOST_PASSWORD`, `DEFAULT_FROM_EMAIL` | Production SMTP for OTPs | Valid SMTP / App Password |
| `GEMINI_API_KEY`, `GEMINI_MODEL`, `GEMINI_TIMEOUT_MS`, `AI_RATE_LIMIT_PER_MINUTE` | Server-side Gemini AI | Valid key stored backend-only |

OTP values are never returned to the app. To deliver them to the entered Gmail address,
set `EMAIL_HOST_USER` to the sending Gmail account and `EMAIL_HOST_PASSWORD` to its
Google App Password in `karigor_backend/.env`, then restart the backend. Without SMTP
credentials, OTP requests return a configuration error instead of appearing to succeed.

---

## Flutter Production API Configuration & Android Release Builds

- **Release Security Behavior:**
  - `android/app/src/main/AndroidManifest.xml` sets `android:usesCleartextTraffic="false"` (HTTPS/WSS enforced in release builds; `src/debug/` and `src/profile/` allow cleartext only for local dev/profiling).
  - `ApiService.baseUrl` rejects unconfigured builds in `kReleaseMode` (`--dart-define=API_BASE_URL=https://api.yourdomain.com/api` required; optional `--dart-define=WS_BASE_URL=wss://api.yourdomain.com`).
  - `android/app/build.gradle.kts` reads `karigor_khoj/android/key.properties` (see `key.properties.example`; git-ignored) for Play Store signing and sets `applicationId = "com.karigorkhoj.app"`.

### Build Release APK & App Bundle (AAB)
```powershell
cd karigor_khoj
flutter pub get
flutter analyze
flutter test -r expanded
flutter build apk --release --dart-define=API_BASE_URL=https://api.yourdomain.com/api
flutter build appbundle --release --dart-define=API_BASE_URL=https://api.yourdomain.com/api
```

---

## Testing Instructions

- **Backend:**
  ```powershell
  cd karigor_backend
  .\venv\Scripts\python.exe manage.py check
  .\venv\Scripts\python.exe manage.py makemigrations --check --dry-run
  .\venv\Scripts\python.exe manage.py collectstatic --noinput
  .\venv\Scripts\python.exe manage.py test -v 2
  ```
- **Flutter:**
  ```powershell
  cd karigor_khoj
  flutter pub get
  flutter analyze
  flutter test -r expanded
  ```

---

## Backup and Restore Overview

- **Backup PostgreSQL (custom compressed dump):**
  ```bash
  ./scripts/backup_postgres.sh ./backups
  ```
- **Restore PostgreSQL:**
  ```bash
  ./scripts/restore_postgres.sh ./backups/karigor_khoj_YYYYMMDD_HHMMSS.dump
  ```
- Also schedule regular backups of the `media_data` volume / `karigor_backend/media/` directory alongside PostgreSQL dumps.
