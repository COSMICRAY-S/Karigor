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

## Phase 3: Complete Authentication, Email Verification, OTP and User Profile Management

**Status:** Completed

- **Automated in Phase 3:**
  - Development OTP delivery defaults to Django's `console.EmailBackend` when SMTP credentials are omitted, so local registration, email verification, new-device verification, and password reset work without external SMTP setup.
  - `setup.ps1` / `setup.sh` and Django migrations (`accounts/0002_...`, `profiles/0003_...`) automatically handle all new fields, tables (`EmailOTP`), and indexes.
  - Flutter `flutter_secure_storage` and persistent backend-validated `device_id` generation are automated in `AuthProvider`.

### Unavoidable Manual Tasks (Only When Enabling Real Email Delivery)

#### 1. Configure Real SMTP / Gmail App Password (Only If Sending Live Emails Instead of Console OTPs)
1. **Why it is necessary:** Sending real verification and new-device OTP emails to users' inboxes requires private SMTP account credentials that cannot be auto-generated.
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
4. **Expected result:** Django automatically switches from `console.EmailBackend` to `smtp.EmailBackend` and delivers OTP emails to real inboxes.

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
  - Local WebSockets work without Redis using `channels.layers.InMemoryChannelLayer`, and Flutter automatically falls back to HTTP `after_id` polling whenever WebSocket connections are unavailable.
  - Updated `setup.ps1`, `setup.sh`, `karigor_backend/requirements.txt`, and `karigor_backend/.env.example`.

### Unavoidable Manual Tasks (Required Only to Enable Live Gemini AI Responses)

#### 1. Add Your Google Gemini API Key (`GEMINI_API_KEY`) to `karigor_backend/.env`
1. **Why it is necessary:** Calling Google's Gemini models from the Django backend requires a private API key issued to your Google account. Never place API keys inside Flutter code or commit `.env` to Git. (Without this key, the rest of the app and 1-on-1 messaging continue working normally, while AI chat displays a configuration notice.)
2. **Exact location / website:**
   - Google AI Studio: https://aistudio.google.com/app/apikey
   - Local backend env file: `karigor_backend/.env`
3. **Exact steps:**
   - Generate an API key in Google AI Studio.
   - Open `karigor_backend/.env` and set:
     ```env
     GEMINI_API_KEY=your_gemini_api_key_here
     GEMINI_MODEL=gemini-2.5-flash
     ```
   - Start (or restart) the Django/Daphne backend server:
     ```powershell
     cd karigor_backend
     .\venv\Scripts\daphne.exe -b 0.0.0.0 -p 8000 config.asgi:application
     ```
4. **Verification:**
   - Call `GET http://localhost:8000/api/ai/status/` with a Bearer JWT token and verify `{"configured": true, "model": "gemini-2.5-flash"}`, or open **Karigor AI Chat** in the app and send a message.

#### 2. Optional Production Multi-Worker Real-Time Scaling (Redis — Not Required Locally)
1. **Why it is necessary:** Local development uses `InMemoryChannelLayer`, which works out of the box without external services. If deploying multiple ASGI workers in production, a shared Redis channel layer is needed so WebSocket broadcasts reach all workers.
2. **Steps (production only):** Install `channels-redis` and set `REDIS_URL=redis://localhost:6379/0` in `karigor_backend/.env`.
