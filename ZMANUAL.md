# Karigor Khoj — Manual Setup & Operations Guide (`ZMANUAL.md`)

> This file tracks **only** tasks that genuinely require direct human action (installing missing prerequisites, providing real external/database credentials, or external dashboard setup). All repetitive setup, environment generation, database schema creation, migrations, category/skill seeding, and verification are automated via `setup.ps1` (Windows), `setup.sh` (Linux/macOS), and Django migrations.

---

## Automated One-Command Setup (No Manual Steps for Local Dev)

Run the automated setup script from the project root:

- **Windows (PowerShell):**
  ```powershell
  .\setup.ps1
  ```
- **Linux / macOS:**
  ```bash
  chmod +x setup.sh && ./setup.sh
  ```

This automatically creates `karigor_backend/venv`, installs `requirements.txt`, generates `karigor_backend/.env` with a cryptographically random `DJANGO_SECRET_KEY`, runs `manage.py check`, `manage.py makemigrations --check --dry-run`, `manage.py migrate` (creating all tables, indexes, constraints, and seeding 12 bilingual service categories & skills), runs the backend test suite, and runs `flutter pub get` when Flutter is available.

---

## Phase 1: Project Audit & Development Planning (Preserved)

**Status:** Completed (Read-only inspection; no code or database changes made)

- **Change Note (Phase 2 Update):** Phase 1's baseline Node.js/Express run commands (`npm install`, `npm run dev`, `schema.sql`) have been superseded by the Django REST Framework backend and automated `setup.ps1` / `setup.sh` scripts. Legacy Express files remain in `karigor_backend/` for reference only.

---

## Phase 2: Django Backend and Database Development (Updated — Minimized Manual Tasks)

**Status:** Completed

- **Change Note:** Repetitive backend tasks previously listed in Phase 2 (`.venv` creation, `pip install`, `.env` secret generation, `CREATE DATABASE`, `makemigrations`, `migrate`, `check`, and `test` commands) are now fully automated by `setup.ps1`, `setup.sh`, and Django migration `profiles/migrations/0002_seed_categories_and_skills.py`.

### Unavoidable Manual Tasks (Only When Applicable)

#### 1. Install Essential Software (Only on a Fresh Machine Missing Prerequisites)
1. **Why it is necessary:** `setup.ps1` / `setup.sh` require Python 3.11+ (and Flutter SDK if running the mobile app) to already be installed on the OS.
2. **Exact location / website:**
   - Python 3.11+: https://www.python.org/downloads/
   - Flutter SDK: https://docs.flutter.dev/get-started/install
   - PostgreSQL (optional — only if not using the automatic SQLite dev database): https://www.postgresql.org/download/
3. **Exact steps:** Download and install the required runtime(s) and ensure `python` (or `python3`) and `flutter` are added to your system `PATH`.
4. **Expected result:** `python --version` reports `3.11+` and `flutter --version` succeeds in a new terminal.

#### 2. Provide Real PostgreSQL Credentials (Only If Switching from SQLite to PostgreSQL)
1. **Why it is necessary:** Local development works out-of-the-box with SQLite (`db.sqlite3`) without any credentials. Real database passwords cannot be committed to the repository and must be supplied by you if connecting to PostgreSQL.
2. **Exact location / file:** `karigor_backend/.env`
3. **Exact steps:**
   - If your existing PostgreSQL `karigor_khoj` database contains legacy Node.js tables (`users`, `karigor_profiles`, `job_requests`, `reviews`), back it up first before migrating:
     ```powershell
     pg_dump -U postgres -d karigor_khoj -f karigor_khoj_backup.sql
     ```
   - Open `karigor_backend/.env`, uncomment `DB_ENGINE=postgresql`, and set `DATABASE_URL` with your real PostgreSQL password (or point to a fresh database name such as `karigor_khoj_v2`).
   - Re-run `.\setup.ps1` (or `./setup.sh`) so Django creates the database (if `psql` is available) and applies all migrations automatically.
4. **Expected result:** `manage.py check` and `manage.py migrate` succeed against PostgreSQL with all tables and seeded categories present.

#### 3. External & Production Credentials (Only When Deploying or Enabling External Services)
1. **Why it is necessary:** Production server hosts, SMTP/email passwords (for live OTP email delivery), and Firebase service-account keys (for live push notifications) are private external credentials that cannot be auto-generated.
2. **Exact location / website:** Your hosting provider / email provider (e.g., Gmail App Passwords at https://myaccount.google.com/apppasswords) / Firebase Console (https://console.firebase.google.com/) and your production `karigor_backend/.env`.
3. **Exact steps:** Set `DJANGO_DEBUG=False`, a unique production `DJANGO_SECRET_KEY`, `DJANGO_ALLOWED_HOSTS`, `CORS_ALLOWED_ORIGINS`, and production `DATABASE_URL` on the target server environment before starting the app.
4. **Expected result:** Django serves the API securely in production mode with your configured hostnames and external services.


---

## Phase 3: Authentication, Email Verification and User Profile Management

**Status:** Completed

- **Development/Demo authentication:** Set `AUTH_REQUIRE_VERIFICATION=False` in `karigor_backend/.env`, then restart Django. Registration and email/password login issue normal access and refresh tokens directly; OTP is not required for email verification, device trust, new-device login, logout/login, or app session restoration. The backend still validates the password, hashes passwords, and validates tokens. Existing inactive/unverified accounts are activated on their first successful password login. No user or OTP records are deleted.
- **Production authentication:** Keep `AUTH_REQUIRE_VERIFICATION=True` (the default and the value in `.env.production.example`). The backend remains the source of this policy; Flutter does not set or override it. Email verification and new-device verification may then require OTP. Never disable verification in production unless that is an intentional deployment decision.
- **Password recovery:** Forgot-password recovery continues to require email OTP as a separate account-protection flow. Configure SMTP if users need to receive recovery codes outside local development.
- **Automated in Phase 3:**
  - `setup.ps1` / `setup.sh` and Django migrations (`accounts/0002_...`, `profiles/0003_...`) handle existing account fields, OTP/device tables, and indexes without deleting account data.
  - Flutter `flutter_secure_storage` persists access/refresh tokens, and the backend validates restored sessions on app restart.

### SMTP Setup (Required for Production Verification or Password Recovery)

#### 1. Configure Real SMTP / Gmail App Password
1. **Why it is necessary:** Production verification and password-recovery codes must be delivered to users' inboxes.
2. **Exact location / website:**
   - Google Account App Passwords: https://myaccount.google.com/apppasswords (or your SMTP provider's dashboard)
   - Local config file: `karigor_backend/.env`
3. **Exact steps:**
   - Enable 2-Step Verification on your Gmail account and generate a 16-character App Password.
   - Add the following to `karigor_backend/.env` (never commit `.env`):
     ```env
     EMAIL_HOST=smtp.gmail.com
     EMAIL_PORT=587
     EMAIL_USE_TLS=True
     EMAIL_HOST_USER=your_email@gmail.com
     EMAIL_HOST_PASSWORD=your_16_char_app_password
     DEFAULT_FROM_EMAIL=your_email@gmail.com
     ```
   - Restart the Django server.
4. **Expected result:** Django uses the configured SMTP backend for verification and recovery email.

---

## Phase 4: Marketplace, Service Request & Booking System

**Status:** Completed

No additional manual setup required for Phase 4.

- **Automated in Phase 4:**
  - All new database tables and constraints (`ServiceRequestImage`, `ServiceApplication`, updated `ServiceRequest` and `Booking` fields/partial unique constraints) are created automatically via Django migration `bookings/migrations/0002_serviceapplication_servicerequestimage_and_more.py` when running `setup.ps1`, `setup.sh`, or `python manage.py migrate`.
  - No new third-party Python or Flutter package dependencies were added in Phase 4.
  - Concurrency locking (`transaction.atomic()`, `select_for_update()`, conditional `UPDATE`, and DB unique constraint `uniq_sr_single_accepted_app`) and media storage for optional `ServiceRequestImage` uploads work automatically under the existing local/PostgreSQL configuration.

---

## Phase 5: Persistent Chat System & Google Gemini AI Integration

**Status:** Completed

- **Automated in Phase 5:**
  - Installed and configured `google-genai` (official Google GenAI Python SDK), `channels`, `daphne`, and Flutter `web_socket_channel`.
  - Applied migrations `messaging/0002_conversation_booking_conversation_service_request_and_more.py` and `ai_assistant/0002_aiconversation_archived_at_aiconversation_model_name_and_more.py`.
  - `setup.ps1` / `setup.sh` automatically append missing Phase 5 `.env` defaults (`DJANGO_DEBUG`, `DJANGO_ALLOWED_HOSTS`, `GEMINI_API_KEY`, `GEMINI_MODEL`, `GEMINI_TIMEOUT_MS`, `AI_RATE_LIMIT_PER_MINUTE`) to existing `.env` files without overwriting existing credentials.
  - Local WebSockets work without Redis using `channels.layers.InMemoryChannelLayer`, and Flutter automatically falls back to HTTP `after_id` polling whenever WebSocket connections are unavailable.

### Unavoidable Manual Tasks (Phase 5)

#### 1. Add Your Google Gemini API Key (`GEMINI_API_KEY`) to `karigor_backend/.env`
1. **Why it is necessary:** Calling Google's Gemini models from the Django backend requires a private API key issued to your Google account. Never place API keys inside Flutter code or commit `.env` to Git. *(Without this key, the rest of the app and 1-on-1 messaging continue working normally, while AI chat displays a configuration notice.)*
2. **Exact location / website:**
   - Google AI Studio: https://aistudio.google.com/app/apikey
   - Local backend env file: `karigor_backend/.env`
3. **Exact steps:**
   - Generate an API key in Google AI Studio.
   - Open `karigor_backend/.env` (run `.\setup.ps1` or `./setup.sh` first if `GEMINI_API_KEY` is not yet listed) and set:
     ```env
     GEMINI_API_KEY=your_gemini_api_key_here
     GEMINI_MODEL=gemini-3.5-flash-lite
     ```
   - Start (or restart) the ASGI server with Daphne (required so both HTTP REST APIs and Phase 5 WebSockets are served; do not use `manage.py runserver` when testing WebSockets):
     - **Windows (PowerShell):**
       ```powershell
       cd karigor_backend
       .\venv\Scripts\daphne.exe -b 0.0.0.0 -p 8000 config.asgi:application
       ```
     - **Linux / macOS:**
       ```bash
       cd karigor_backend
       ./venv/bin/daphne -b 0.0.0.0 -p 8000 config.asgi:application
       ```
4. **Expected result:** `GET http://localhost:8000/api/ai/status/` (with a Bearer JWT token) returns `{"configured": true, "model": "gemini-3.5-flash-lite"}`, and **Karigor AI Chat** persists and returns live Gemini responses.

#### 2. Physical Device Network & OS Runtime Permissions (Only When Testing on Physical Phones)
1. **Why it is necessary:** `ApiService.baseUrl` routes Android Emulator traffic to `http://10.0.2.2:8000/api` and Web/Desktop traffic to `http://localhost:8000/api` automatically, whereas a physical Android/iOS device on Wi-Fi requires your PC's LAN IP, local firewall permission, and interactive OS permission approval.
2. **Exact locations / files:**
   - Flutter run flag (`karigor_khoj/`)
   - OS Firewall (TCP port `8000`)
   - iOS bundle permissions (`karigor_khoj/ios/Runner/Info.plist`, only if building for physical iPhone/iPad)
3. **Exact steps:**
   - Allow inbound TCP port `8000` in Windows Defender Firewall / macOS Firewall and confirm `daphne` is bound to `0.0.0.0:8000`.
   - Find your PC's Wi-Fi IPv4 address (e.g. `192.168.1.25`) and run Flutter with:
     ```bash
     cd karigor_khoj
     flutter run --dart-define=API_BASE_URL=http://YOUR_PC_LAN_IP:8000/api
     ```
   - Grant **Location** and **Photos / Camera** permissions when prompted on the device (`AndroidManifest.xml` already declares `INTERNET`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, and `usesCleartextTraffic`). If building for iOS hardware, add `NSLocationWhenInUseUsageDescription`, `NSPhotoLibraryUsageDescription`, and `NSCameraUsageDescription` in `karigor_khoj/ios/Runner/Info.plist`.
4. **Expected result:** Physical devices authenticate, upload photos, fetch GPS-nearby Karigors, and exchange real-time WebSocket chat messages with your local backend.

#### 3. Optional Production Multi-Worker Real-Time Scaling (Redis — Production Only)
1. **Why it is necessary:** Local development uses `InMemoryChannelLayer`, which works out of the box without external services. When deploying multiple ASGI workers behind an HTTPS/WSS reverse proxy, a shared Redis channel layer is required so WebSocket broadcasts reach all workers. *(Note: Firebase Cloud Messaging push dispatch is not wired in Phases 1–5; only DB and WebSocket notifications are active.)*
2. **Exact location:** Production server environment (`karigor_backend/.env`) and reverse proxy config (forwarding `Upgrade` and `Connection` headers for `wss://`).
3. **Exact steps:** Install `channels-redis` and set `REDIS_URL=redis://127.0.0.1:6379/0` in `karigor_backend/.env`.
4. **Expected result:** WebSocket chat and inbox events broadcast cleanly across all ASGI workers.

---

## Phase 6: Location Management & Bangla/English Localization

**Status:** Completed

**No additional manual setup required for Phase 6.** No paid geocoding API key or new external dashboard configuration is needed (reverse geocoding uses OpenStreetMap Nominatim on the Django backend plus device `geocoding` with an offline Bangladesh district fallback).

- **Automated in Phase 6:**
  - Applied database migrations `profiles/migrations/0004_karigorprofile_district_karigorprofile_division_and_more.py` and `bookings/migrations/0003_servicerequest_district_servicerequest_division_and_more.py` (automatically executed by `setup.ps1`, `setup.sh`, and `python manage.py migrate`).
  - Added local + backend Bangladesh administrative location hierarchies (all 8 divisions, 64 districts, and upazilas/thanas) so manual selection works offline without external APIs.
  - Added Flutter `flutter_localizations` + `intl` delegates in `karigor_khoj/pubspec.yaml` (fetched automatically via `flutter pub get` in `setup.ps1`/`setup.sh`) alongside separate English/Bangla translation files and cross-device backend `preferred_language` sync (`PATCH /api/auth/me`).
  - Updated `karigor_khoj/ios/Runner/Info.plist` with foreground `NSLocationWhenInUseUsageDescription`, `NSPhotoLibraryUsageDescription`, and `NSCameraUsageDescription` keys (no background location permission is requested).

- **Runtime User Action Only (Not Setup):**
  - When a user taps **Auto Detect Location** inside Location Settings, Profile Edit, Home, or Service Request creation, Android/iOS will prompt once for foreground location access (`ACCESS_FINE_LOCATION` / `NSLocationWhenInUseUsageDescription`) so GPS coordinates can be read and shown in a confirmation dialog before saving. If denied or offline, manual Division → District → Upazila → Area selection works without any permissions.

---

## Phase 7: Complete UI/UX Redesign & Visual Polish

**Status:** Completed

**No additional manual setup required for Phase 7.** All Phase 7 improvements are in the Flutter presentation layer (`karigor_khoj/lib/theme/`, `karigor_khoj/lib/widgets/`, `karigor_khoj/lib/screens/`, `karigor_khoj/lib/l10n/`) and preserve 100% of Phases 1–6 Django REST Framework APIs, database schema, WebSocket/polling chat, Gemini AI, location privacy, and EN/BN persistence.

- **Automated in Phase 7:**
  - Centralized design tokens (`AppColors`, `AppSpacing`, `AppRadius`, `AppTextStyles`, `AppTheme.lightTheme`) in `karigor_khoj/lib/theme/app_theme.dart`.
  - Shared UI primitives (`ResponsiveContentFrame`, `AppSectionHeader`, `AppSurfaceCard`, `AppStatusBadge`, `AppLoadingState`, `AppEmptyState`, `AppErrorState`, `showAppConfirmDialog`) and unified marketplace cards (`ServiceRequestSummaryCard`, `BookingSummaryCard`, `ProviderCard`).
  - Responsive role-based navigation shells:
    - **Seeker:** `Home`, `Explore Karigors`, `Service Requests`, `Bookings`, `Messages`, `Profile` (`NavigationBar` + `NavigationDrawer` on phones `< 720dp`, `NavigationRail` on tablets/wide screens `>= 720dp`).
    - **Karigor:** `Dashboard`, `Find Service Requests`, `My Services`, `Bookings`, `Messages`, `Profile` (`NavigationBar` + `NavigationDrawer` on phones `< 720dp`, `NavigationRail` on tablets/wide screens `>= 720dp`).
  - Full Bangla/English translation coverage across navigation, empty/error states, confirmation dialogs, AI presets, and profile sections in `karigor_khoj/lib/l10n/translations_en.dart` and `karigor_khoj/lib/l10n/translations_bn.dart`.

### Verification Commands (Phase 7)
- **Flutter analysis & tests (`karigor_khoj/`):**
  ```powershell
  cd karigor_khoj
  flutter analyze
  flutter test -r expanded
  flutter build apk --debug
  ```
- **Django backend regression check (`karigor_backend/`):**
  ```powershell
  cd karigor_backend
  .\venv\Scripts\python.exe manage.py test -v 2
  ```

---

## Phase 8: Final Testing, Bug Fixing, Security Audit & Verification

**Status:** Completed

**No additional manual setup required for Phase 8.** All Phase 8 security fixes (persistent OTP attempt lockout across failed verifications, read-only role protection & phone validation on `/api/auth/me`, Bangladesh administrative field preservation on service request edits, address privacy masking on unaccepted applications, production env security guards in `config/settings.py`), Flutter resilience fixes (20s/35s HTTP timeouts, single-flight concurrent JWT refresh deduplication, safe non-JSON error handling, dialog/sheet `TextEditingController` disposal, inbox socket reconnect & auth guard), and regression/integration test suites run automatically with zero schema migrations or manual steps.

### Summary of Task Separation (Phase 8)
- **Automatically Completed Tasks:**
  - Verified Django system check (`manage.py check`), zero unapplied migrations (`makemigrations --check --dry-run`), and SQLite foreign-key/database integrity (`PRAGMA integrity_check = ok`, `PRAGMA foreign_key_check = []`) while preserving all existing DB data.
  - Added automated backend regression tests (`accounts.tests`, `bookings.tests` — 27 tests total passing) and Flutter widget, responsive, and loopback HTTP integration tests (`flutter analyze` = 0 issues, `flutter test -r expanded` = 29 tests passing, `flutter build apk --debug` built cleanly).
  - Added environment-controlled production HTTPS/HSTS/cookie hardening inside `karigor_backend/config/settings.py` when `DJANGO_DEBUG=False`.
- **Required Manual Tasks (Local External Features Only, Unchanged from Phases 3–5):**
  - **Live Gemini AI replies:** Add a valid Google AI Studio key to `GEMINI_API_KEY` in `karigor_backend/.env` (see Phase 5 section above; without this key, `AIStatusView` reports `configured: false` and live Gemini API requests cannot execute).
  - **Live OTP email delivery:** Add real `EMAIL_HOST_USER` and `EMAIL_HOST_PASSWORD` in `karigor_backend/.env` if enabling production verification or email-based password recovery (see Phase 3 section above).
  - **Physical phone permissions:** Grant runtime Location and Photos/Camera permissions on device prompts when testing physical hardware.

### Optional Production Configuration Checklist (Before Real-World Deployment)
*(Audit findings from `manage.py check --deploy` and production readiness review; not needed for local development.)*

1. **Why it is required:** Local defaults (`DJANGO_DEBUG=True`, SQLite, `InMemoryChannelLayer`, wildcard hosts, HTTP transport) are designed for offline local development, whereas public production servers require HTTPS enforcement, secret isolation, multi-worker WebSocket state, and managed storage/backups.
2. **Exact location:** Server environment / `karigor_backend/.env`, reverse proxy (Nginx / Caddy / Cloud Load Balancer), and ASGI process manager (`systemd` / Docker / supervisor).
3. **Exact production steps:**
   - Set `DJANGO_DEBUG=False` and generate a unique 50+ character `DJANGO_SECRET_KEY` (never reuse a dev key or leave `django-insecure-*`).
   - Restrict `DJANGO_ALLOWED_HOSTS=api.yourdomain.com` and `CORS_ALLOWED_ORIGINS=https://app.yourdomain.com` (never `*`).
   - Run behind an HTTPS/WSS reverse proxy forwarding `X-Forwarded-Proto: https` and WebSocket `Upgrade` / `Connection` headers; keep `DJANGO_SECURE_SSL_REDIRECT=True`, `DJANGO_SESSION_COOKIE_SECURE=True`, `DJANGO_CSRF_COOKIE_SECURE=True`, and configure `DJANGO_SECURE_HSTS_SECONDS=31536000` once HTTPS is verified.
   - Use PostgreSQL (`DB_ENGINE=postgresql`, `DATABASE_URL=...`) with automated daily `pg_dump` backups and tested restore procedures.
   - Install `channels-redis` and set `REDIS_URL=redis://127.0.0.1:6379/0` when running multiple Daphne/Uvicorn ASGI workers.
   - Run `python manage.py collectstatic --noinput` and configure persistent media volume or S3-compatible object storage for `MEDIA_ROOT` uploads, plus structured file/centralized error logging.
   - Store `GEMINI_API_KEY` and SMTP credentials in your host secret manager (never in Flutter code or Git).
4. **Expected result & verification procedure:**
   - After setting production `.env` values, run:
     ```powershell
     cd karigor_backend
     .\venv\Scripts\python.exe manage.py check --deploy
     ```
   - Confirm zero `security.W004/W008/W009/W012/W016/W018` warnings, `https://api.yourdomain.com/` returns HTTP 200 health JSON, and `wss://api.yourdomain.com/ws/inbox/?token=<jwt>` connects cleanly.

---

## Phase 9: Production Deployment & Release

**Status:** Provider-Independent Release & Deployment Configuration Completed *(Not Yet Deployed to a Live Server)*

- **Automatically Prepared in Phase 9:**
  - Hardened `karigor_backend/config/settings.py` (no wildcard `ALLOWED_HOSTS` when `DJANGO_DEBUG=False`, `DJANGO_CSRF_TRUSTED_ORIGINS`, `EMAIL_TIMEOUT`, `CONN_HEALTH_CHECKS` + optional `DB_SSLMODE`, and rotating structured file logging to `karigor_backend/logs/karigor.log` without logging secrets).
  - Added `GET /api/health/` database readiness probe (`config/urls.py`).
  - Added provider-neutral production automation: `karigor_backend/.env.production.example`, `karigor_backend/requirements-prod.txt`, `karigor_backend/Dockerfile`, `karigor_backend/.dockerignore`, `karigor_backend/docker-entrypoint.sh`, `docker-compose.prod.yml`, `deploy/Caddyfile`, `deploy/nginx.conf`, `scripts/deploy_prod.sh`, `scripts/backup_postgres.sh`, and `scripts/restore_postgres.sh`.
  - Updated Flutter & Android for HTTPS-only release builds (`android/app/src/main/AndroidManifest.xml` with `usesCleartextTraffic="false"` and user-facing label `Karigor Khoj`, debug/profile manifests preserving local emulator HTTP dev, `applicationId="com.karigorkhoj.app"`, `key.properties` Gradle release signing hook + `key.properties.example`, `.gitignore` exclusions for `.jks`/`.keystore`/`key.properties`, and `--dart-define=API_BASE_URL` / `WS_BASE_URL` release guard in `lib/services/api_service.dart`).

### Unavoidable Manual Tasks Before Going Live

#### 1. Domain, Hosting Server, DNS & HTTPS Reverse Proxy
1. **Why it is necessary:** Purchasing a domain name, provisioning a server/VPS (e.g., Ubuntu VM, DigitalOcean, Hetzner, AWS EC2, or Railway/Render), and pointing DNS `A`/`AAAA` records to your server IP require real ownership and account billing/DNS control.
2. **Exact location:** Your Domain Registrar DNS dashboard & VPS/Cloud server terminal.
3. **Exact steps:**
   - Create an `A` record for `api.yourdomain.com` pointing to your server's public IPv4 address (wait for DNS propagation).
   - Ensure firewall ports `80` (HTTP Let's Encrypt ACME challenge & redirect) and `443` (HTTPS/WSS) are open; keep PostgreSQL (`5432`) and Redis (`6379`) closed to the public internet.
   - Start with `API_DOMAIN=api.yourdomain.com` using `docker-compose.prod.yml` (Caddy automatically provisions Let's Encrypt TLS certificates) or configure Certbot + `deploy/nginx.conf`.
4. **Expected result:** `https://api.yourdomain.com/api/health/` serves valid TLS with HTTP `200`.
5. **Verification procedure:**
   ```bash
   curl -fsS https://api.yourdomain.com/api/health/
   ```

#### 2. Production Environment Variables (`karigor_backend/.env`) — Secret Key, PostgreSQL, Redis, SMTP & Gemini
1. **Why it is necessary:** Real cryptographic keys, database passwords, SMTP credentials, and Gemini API keys must never be generated with static defaults or stored in Git.
2. **Exact location:** Server file `karigor_backend/.env` (created from `karigor_backend/.env.production.example`).
3. **Exact steps:**
   - Copy template: `cp karigor_backend/.env.production.example karigor_backend/.env`
   - Generate a 64+ character secret key: `python3 -c "import secrets; print(secrets.token_urlsafe(64))"` and set `DJANGO_SECRET_KEY=...`.
   - Set `DJANGO_DEBUG=False`, `DJANGO_ALLOWED_HOSTS=api.yourdomain.com`, `CORS_ALLOWED_ORIGINS=https://app.yourdomain.com`, `DJANGO_CSRF_TRUSTED_ORIGINS=https://api.yourdomain.com,https://app.yourdomain.com`.
   - Set real `DB_NAME`, `DB_USER`, `DB_PASSWORD`, `DATABASE_URL`, and `REDIS_URL=redis://redis:6379/0`.
   - Set `AUTH_REQUIRE_VERIFICATION=True` and real `EMAIL_HOST_USER`, `EMAIL_HOST_PASSWORD`, and `DEFAULT_FROM_EMAIL` when requiring production email verification or password recovery.
   - Set `GEMINI_API_KEY=...` from Google AI Studio (`https://aistudio.google.com/app/apikey`).
4. **Required environment variables:** `DJANGO_SECRET_KEY`, `DJANGO_DEBUG=False`, `DJANGO_ALLOWED_HOSTS`, `DJANGO_CSRF_TRUSTED_ORIGINS`, `DB_ENGINE=postgresql`, `DATABASE_URL`, `DB_PASSWORD`, `REDIS_URL`, `EMAIL_HOST_USER`, `EMAIL_HOST_PASSWORD`, `GEMINI_API_KEY`.
5. **Expected result:** Django passes deployment security checks and connects to PostgreSQL, Redis, SMTP, and Gemini securely.
6. **Verification procedure:**
   ```bash
   cd karigor_backend
   python3 manage.py check --deploy
   python3 manage.py migrate
   python3 manage.py collectstatic --noinput
   ```

#### 3. Generate Real Android Release Keystore & `key.properties`
1. **Why it is necessary:** Google Play and Android release distribution require your private upload keystore; generating a dummy/shared keystore inside the repo would be insecure and rejected/non-transferable on Play Store.
2. **Exact location:** Local release build machine: `karigor_khoj/android/upload-keystore.jks` and `karigor_khoj/android/key.properties` (from `karigor_khoj/android/key.properties.example`). Both are git-ignored — **back them up offline safely; losing your Play signing key prevents future updates**.
3. **Exact steps:**
   - Generate your upload keystore (Java JDK `keytool`):
     ```powershell
     cd karigor_khoj\android
     keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
     ```
   - Copy `karigor_khoj/android/key.properties.example` to `karigor_khoj/android/key.properties` and enter your chosen passwords (`storeFile=upload-keystore.jks`, `keyAlias=upload`, `storePassword=...`, `keyPassword=...`).
   - Build signed release artifacts pointing to your live HTTPS API:
     ```powershell
     cd karigor_khoj
     flutter build apk --release --dart-define=API_BASE_URL=https://api.yourdomain.com/api
     flutter build appbundle --release --dart-define=API_BASE_URL=https://api.yourdomain.com/api
     ```
4. **Expected result:** Signed `build/app/outputs/flutter-apk/app-release.apk` and `build/app/outputs/bundle/release/app-release.aab` connecting strictly over HTTPS/WSS.
5. **Verification procedure:** Install `app-release.apk` on a physical Android device and test registration/login according to the configured verification policy, profile edit, image upload, service request creation, WebSocket chat, Gemini AI, and location detection against `https://api.yourdomain.com/api`.

#### 4. Google Play Console Setup & Scheduled Server Backups (If Publishing / Hosting Live)
1. **Why it is necessary:** Store listing, app signing enrollment, privacy policy declaration (location/camera access), and automated off-server backup cron schedules require your developer account and server cron configuration.
2. **Exact location:** Google Play Console (`https://play.google.com/console`) and server `crontab`.
3. **Exact steps:**
   - In Play Console, create the app matching package ID `com.karigorkhoj.app` (or override with `-PAPP_ID=...`), complete Data Safety & privacy disclosures, and upload `app-release.aab` to Internal Testing first.
   - On the server, schedule daily backups via cron (`crontab -e`):
     `0 3 * * * cd /path/to/32Project && ./scripts/backup_postgres.sh /var/backups/karigor_khoj`
4. **Expected result:** App bundle passes Play Console pre-launch checks and daily `.dump` backups verify via `./scripts/restore_postgres.sh` on staging.

---

## Development/Demo Authentication Policy

- `karigor_backend/.env.example` sets `AUTH_REQUIRE_VERIFICATION=False` for the local demo. The active `.env` value is read by Django; restart the backend after changing it.
- The production template sets `AUTH_REQUIRE_VERIFICATION=True`. This backend-only switch controls email and new-device verification; Flutter does not override it.
- With verification disabled, email/password registration and login return standard JWT access/refresh tokens. Registration and valid login—including from a new device—go directly to the role's Home screen. A valid password is still required, and existing inactive/unverified users are activated only after successful password authentication.
- Account records, profiles, hashed passwords, and OTP tables are preserved. Forgot-password recovery still uses email OTP, as a separate security control.
- **Test results (2026-12-08):**
  - `python manage.py test`: 34 tests passed, including demo direct registration/login, existing unverified account activation, invalid-password rejection, new-device login, logout/relogin, refresh-token rotation/expiry, plus the OTP-enabled regression suite.
  - `python manage.py check`: passed.
  - `python manage.py makemigrations --check --dry-run`: no changes detected.
  - `flutter analyze`: no issues found.
  - `flutter test -r expanded`: 37 tests passed, including direct registration/login Home navigation and restored-session coverage.
