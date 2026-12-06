# Karigor Khoj (কারিগর খোঁজ)

**Karigor Khoj** is a full-stack local home-service marketplace connecting **Service Seekers** with skilled local service providers (**Karigors**) across Bangladesh through location-aware discovery, structured service-request bidding and bookings, persistent real-time messaging, server-side Google Gemini AI triage, and reactive Bangla/English localization.

---

## Main Features

- **Authentication, OTP & Device Trust (`accounts`)**:
  - Email + password registration with 6-digit hashed OTP email verification (`/api/auth/register`, `/api/auth/verify-email`, `/api/auth/resend-otp`).
  - JWT authentication (`SimpleJWT` access + rotating blacklisted refresh tokens) with device registration & OTP verification on new/untrusted devices (`/api/auth/verify-device`, `/api/devices/`).
  - OTP-verified password reset, session restoration (`/api/auth/me`), and shared-account Seeker/Karigor role switching (`/api/auth/switch-role`).
- **Profiles, Media & Marketplace (`profiles`)**:
  - Separate `SeekerProfile` and `KarigorProfile` on a shared `User` account, online/offline toggle, bilingual categories & skills, and avatar + portfolio photo uploads (`Pillow`-validated size, extension, and image integrity).
  - Public Karigor marketplace (`/api/providers`) with search, category/skill filters, Bangladesh administrative/GPS location filtering, rating/rate/experience sorting, and Haversine distance calculation.
- **Service Requests, Bidding & Concurrency-Safe Bookings (`bookings`)**:
  - Full `ServiceRequest` lifecycle (`open` → `pending` → `booked` → `in_progress` → `completed` / `cancelled`) with photo uploads, edit/cancel/archive/delete, and Karigor job applications (`/api/service-applications/`).
  - Atomic Karigor acceptance (`transaction.atomic()`, `select_for_update()`, conditional update, and DB constraint `uniq_sr_single_accepted_app`) preventing double-booking race conditions, plus direct `BookingRequest` workflows and verified `Review` ratings.
- **Persistent Messaging (`messaging` + `notifications`)**:
  - Private participant-scoped 1-on-1 conversations linked to service requests/bookings, duplicate-conversation prevention, server timestamps, unread counts, pagination (`before_id` & page/page_size), and DB-backed notifications.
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
- **Backend:** Django 5, Django REST Framework, `djangorestframework-simplejwt` (with `token_blacklist`), `django-channels`, `daphne`, `django-cors-headers`, `django-filter`, `drf-spectacular`, `Pillow`, `google-genai`, `python-dotenv`, `psycopg[binary]`
- **Database:** SQLite (`db.sqlite3`) default for local dev / PostgreSQL (`psycopg`) for PostgreSQL dev & production

---

## Architecture

- **Client:** Flutter mobile/web/desktop app communicates with Django over REST HTTP (`ApiService` with single-flight JWT refresh deduplication and 20s/35s request timeouts) and WebSockets (`wss`/`ws` with JWT authentication and HTTP `after_id` polling fallback).
- **Server:** ASGI entrypoint (`config/asgi.py`) routes `http` traffic to DRF views/services and `websocket` traffic through `JWTAuthMiddleware` to Channels `ChatConsumer` and `InboxConsumer`.
- **Note:** Legacy prototype Express files (`server.js`, `db.js`, `routes/`, `package.json`) remain unused in `karigor_backend/` for historical reference only; the active application stack is exclusively **Flutter + Django REST Framework**.

---

## Folder Structure

```text
32Project/
├── karigor_backend/            # Django 5 + DRF + Channels backend
│   ├── accounts/               # Custom User, EmailOTP, DeviceRegistration, JWT & OTP flows
│   ├── ai_assistant/           # Gemini AI integration, AIConversation & AIMessage
│   ├── bookings/               # ServiceRequest, ServiceApplication, BookingRequest, Booking, Review
│   ├── config/                 # settings.py, urls.py, asgi.py, wsgi.py
│   ├── core/                   # Permissions, pagination, exception handler, image/geo utils
│   ├── messaging/              # Conversation, Message, Channels consumers & WebSocket JWT middleware
│   ├── notifications/          # Persistent in-app notifications API
│   ├── profiles/               # Categories, skills, Seeker/Karigor profiles, BD locations & media
│   ├── manage.py
│   ├── requirements.txt
│   └── .env.example
├── karigor_khoj/               # Flutter application
│   ├── lib/
│   │   ├── data/               # Offline Bangladesh 8 divisions / 64 districts / upazilas tree
│   │   ├── l10n/               # translations_en.dart & translations_bn.dart
│   │   ├── models/             # User, Provider, ServiceRequest, Booking, Chat, Location models
│   │   ├── screens/            # Auth, Seeker, Karigor, Marketplace, Chat, AI, Location, Profile, Settings
│   │   ├── services/           # ApiService, AuthProvider, LanguageProvider, KarigorRepository, LocationHelper
│   │   ├── theme/              # Centralized AppColors, AppSpacing, AppRadius, AppTextStyles, AppTheme
│   │   ├── widgets/            # AppComponents, ServiceCards, ProviderCard, LocationSelector, LanguageSwitch
│   │   ├── app_router.dart
│   │   └── main.dart
│   ├── test/                   # Unit, widget, responsive & loopback HTTP integration tests
│   └── pubspec.yaml
├── setup.ps1                   # Automated Windows setup & test runner
├── setup.sh                    # Automated Linux/macOS setup & test runner
├── README.md
└── ZMANUAL.md                  # Manual setup & operations guide
```

---

## Prerequisites

- **Python 3.11+**
- **Flutter SDK 3.x+** (with Android SDK if building Android APKs)
- **PostgreSQL** *(optional — local SQLite `db.sqlite3` works automatically when `DB_ENGINE` is unset)*
- **Redis** *(optional — required only for multi-worker production ASGI WebSocket fan-out; local dev uses `InMemoryChannelLayer`)*

---

## Automated Setup Instructions

From the repository root:

- **Windows (PowerShell):**
  ```powershell
  .\setup.ps1
  ```
- **Linux / macOS:**
  ```bash
  chmod +x setup.sh && ./setup.sh
  ```

`setup.ps1` / `setup.sh` automatically create `karigor_backend/venv`, install `requirements.txt`, generate `karigor_backend/.env` with a random `DJANGO_SECRET_KEY`, run Django `check`, `makemigrations --check --dry-run`, `migrate` (including category & skill seeding), run the Django test suite, and run `flutter pub get`.

---

## Django Setup & Database Configuration

1. Navigate to `karigor_backend`, create/activate a virtual environment, and install dependencies:
   ```powershell
   cd karigor_backend
   python -m venv venv
   .\venv\Scripts\Activate.ps1
   pip install -r requirements.txt
   ```
2. **Database configuration (`karigor_backend/.env`):**
   - **SQLite (default local dev):** Leave `DB_ENGINE` commented out or unset (`karigor_backend/db.sqlite3`).
   - **PostgreSQL:** Create DB `CREATE DATABASE karigor_khoj;`, set `DB_ENGINE=postgresql`, and configure `DATABASE_URL=postgresql://postgres:YOUR_PASSWORD@localhost:5432/karigor_khoj`.
3. Apply migrations cleanly (never reset an existing database):
   ```powershell
   python manage.py migrate
   ```

---

## Environment Variables (`karigor_backend/.env`)

Copy `karigor_backend/.env.example` to `karigor_backend/.env` (never commit real `.env` secrets):

| Variable | Purpose | Local Default |
|---|---|---|
| `DJANGO_SECRET_KEY` | Django cryptographic signing key | Generated by `setup.ps1`/`setup.sh` (must be 50+ random chars in prod) |
| `DJANGO_DEBUG` | Debug mode (`False` in production) | `True` |
| `DJANGO_ALLOWED_HOSTS` | Comma-separated allowed hostnames | `localhost,127.0.0.1,10.0.2.2,*` |
| `CORS_ALLOWED_ORIGINS` | Allowed web origins when `DEBUG=False` | Empty (`CORS_ALLOW_ALL_ORIGINS = DEBUG`) |
| `DB_ENGINE` / `DATABASE_URL` | PostgreSQL toggle and connection string | SQLite (`db.sqlite3`) when unset |
| `JWT_ACCESS_DAYS` / `JWT_REFRESH_DAYS` | SimpleJWT token lifetimes | `7` / `30` |
| `EMAIL_HOST_USER` / `EMAIL_HOST_PASSWORD` | Optional SMTP credentials for live OTP emails | Blank (uses Django console backend) |
| `GEMINI_API_KEY` | Server-only Google Gemini API key | Blank (required for live Gemini calls) |
| `GEMINI_MODEL` | Gemini model ID | `gemini-2.5-flash` |
| `GEMINI_TIMEOUT_MS` | Gemini HTTP timeout in ms | `25000` |
| `AI_RATE_LIMIT_PER_MINUTE` | Max AI prompts per user per minute | `20` |
| `REDIS_URL` | Production Redis channel layer URL | Blank (`InMemoryChannelLayer`) |

When `DJANGO_DEBUG=False`, `config/settings.py` also enforces `SECURE_CONTENT_TYPE_NOSNIFF=True`, `X_FRAME_OPTIONS='DENY'`, and supports `DJANGO_SECURE_SSL_REDIRECT`, `DJANGO_SESSION_COOKIE_SECURE`, `DJANGO_CSRF_COOKIE_SECURE`, `DJANGO_SECURE_HSTS_SECONDS`, and `DJANGO_USE_X_FORWARDED_PROTO`.

---

## Flutter Setup & API Configuration

1. Install dependencies:
   ```powershell
   cd karigor_khoj
   flutter pub get
   ```
2. **API Base URL (`ApiService.baseUrl`):**
   - Android Emulator defaults automatically to `http://10.0.2.2:8000/api` (`ws://10.0.2.2:8000/ws/...`).
   - Web / Windows / Linux / macOS Desktop defaults to `http://localhost:8000/api`.
   - Physical devices on the same Wi-Fi must override via Dart define:
     ```powershell
     flutter run --dart-define=API_BASE_URL=http://YOUR_PC_LAN_IP:8000/api
     ```
3. **Gemini Configuration:** Keep `GEMINI_API_KEY` strictly in `karigor_backend/.env`. Never place API keys inside `karigor_khoj/`.
4. **OpenAPI Documentation:** When the backend is running, inspect live API schemas at `http://localhost:8000/api/docs/` (`GET /api/schema/`).

---

## Running Instructions

### 1. Start the Django ASGI Server (HTTP + WebSockets)
Do not use `manage.py runserver` when testing WebSockets; run Daphne instead:
```powershell
cd karigor_backend
.\venv\Scripts\daphne.exe -b 0.0.0.0 -p 8000 config.asgi:application
```
*(Linux/macOS: `./venv/bin/daphne -b 0.0.0.0 -p 8000 config.asgi:application`)*

Health check: `http://localhost:8000/`

### 2. Run the Flutter App
```powershell
cd karigor_khoj
flutter run
```

---

## Testing Instructions

### Django Backend
```powershell
cd karigor_backend
.\venv\Scripts\python.exe manage.py check
.\venv\Scripts\python.exe manage.py makemigrations --check --dry-run
.\venv\Scripts\python.exe manage.py test -v 2
```

### Flutter Frontend & Build
```powershell
cd karigor_khoj
flutter pub get
flutter analyze
flutter test -r expanded
flutter build apk --debug
```

---

## Important Development Notes

- **OTP in Local Dev:** When `EMAIL_HOST_USER`/`EMAIL_HOST_PASSWORD` are unset and `DJANGO_DEBUG=True`, 6-digit OTP codes print to the Django server console and appear in dev OTP hints during registration, new-device login, and password reset.
- **Location Privacy:** Exact street addresses and GPS coordinates on `ServiceRequest` and pending `ServiceApplication` entries are hidden from non-participants until booking acceptance, and `KarigorPublicSerializer` never exposes private phone/email/street addresses.
- **Gemini Live vs Local Mode:** Without a configured `GEMINI_API_KEY` in `karigor_backend/.env`, `GET /api/ai/status/` reports `{"configured": false}` and prompts return a clear HTTP `503` notice rather than fabricated AI answers.
