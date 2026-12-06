# Karigor Khoj — Manual Setup & Operations Guide (`ZMANUAL.md`)

> This file documents **only** tasks that genuinely require direct human action (installing OS prerequisites, providing external API/SMTP/database credentials, physical device network/permission steps, or production server settings). Everything else — Python `venv`, dependency installation, `.env` scaffolding with a generated `DJANGO_SECRET_KEY`, database schema/indexes/constraints, bilingual category & skill seeding, verification checks, and `flutter pub get` — is automated by `setup.ps1`, `setup.sh`, and Django migrations.

---

## Automated One-Command Setup (Local Development)

Run once from the project root after cloning or pulling changes:

- **Windows (PowerShell):**
  ```powershell
  .\setup.ps1
  ```
- **Linux / macOS:**
  ```bash
  chmod +x setup.sh && ./setup.sh
  ```

What this automates:
- Creates `karigor_backend/venv` and installs `karigor_backend/requirements.txt` (Django REST Framework, SimpleJWT, `google-genai`, `channels`, `daphne`, etc.).
- Creates `karigor_backend/.env` from `.env.example` (or appends any missing Phase 2–5 config keys + a cryptographically random `DJANGO_SECRET_KEY` to an existing `.env` without overwriting your values).
- Applies all migrations across `accounts`, `profiles`, `bookings`, `messaging`, `ai_assistant`, `notifications`, and `token_blacklist`, seeding 12 bilingual service categories & skills automatically via `profiles/migrations/0002_seed_categories_and_skills.py`.
- Configures local development defaults automatically: SQLite (`db.sqlite3`), Django `console.EmailBackend` for OTPs, and `channels.layers.InMemoryChannelLayer` for WebSockets (plus HTTP `after_id` polling fallback in Flutter).
- Runs `manage.py check`, `manage.py makemigrations --check --dry-run`, `manage.py test`, and `flutter pub get` (when Flutter is on `PATH`).

Start the ASGI server (supports both HTTP REST APIs and Phase 5 WebSockets) with:
- **Windows:** `cd karigor_backend; .\venv\Scripts\daphne.exe -b 0.0.0.0 -p 8000 config.asgi:application`
- **Linux / macOS:** `cd karigor_backend && ./venv/bin/daphne -b 0.0.0.0 -p 8000 config.asgi:application`

> Note: Do not use `manage.py runserver` when testing real-time WebSockets (`/ws/conversations/<id>/` and `/ws/inbox/`); `'daphne'` is invoked directly for ASGI so synchronous sandbox/CLI checks remain conflict-free.

---

## Unavoidable Manual Tasks (Phases 1–5 Complete Reference)

### 1. Install Essential OS Software (Only on a Fresh Machine Missing Prerequisites)
1. **Why it is necessary:** `setup.ps1`, `setup.sh`, and mobile/desktop builds require Python and the Flutter SDK to already be installed on your operating system.
2. **Exact location / website:**
   - Python 3.11+: https://www.python.org/downloads/
   - Flutter SDK (with Android Studio / Android SDK for Android builds, or Xcode on macOS for iOS builds): https://docs.flutter.dev/get-started/install
   - PostgreSQL (optional — only needed if not using the automatic SQLite dev database): https://www.postgresql.org/download/
3. **Exact steps:** Download and install the required toolchains and ensure `python` (or `python3`) and `flutter` are available on your system `PATH`.
4. **Expected result:** Opening a new terminal and running `python --version` (`3.11+`) and `flutter doctor` completes without missing-SDK errors.

---

### 2. Add Your Google Gemini API Key (`GEMINI_API_KEY`) — Required for Live AI Responses (Phase 5)
1. **Why it is necessary:** Calling Google's Gemini models happens exclusively on the Django backend and requires a private API key issued to your Google account. Never place `GEMINI_API_KEY` inside Flutter code or commit `.env` to Git. *(Without this key, authentication, marketplace, bookings, and 1-on-1 chat still work normally; AI chat shows a configuration notice.)*
2. **Exact location / website:**
   - Google AI Studio: https://aistudio.google.com/app/apikey
   - Local backend config file: `karigor_backend/.env`
3. **Exact steps:**
   - Sign in to Google AI Studio and click **Create API key**.
   - Open `karigor_backend/.env` (run `.\setup.ps1` or `./setup.sh` first if those keys are not present yet) and set:
     ```env
     GEMINI_API_KEY=your_gemini_api_key_here
     GEMINI_MODEL=gemini-2.5-flash
     ```
   - Start or restart the ASGI server:
     ```powershell
     cd karigor_backend
     .\venv\Scripts\daphne.exe -b 0.0.0.0 -p 8000 config.asgi:application
     ```
4. **Expected result:** `GET http://localhost:8000/api/ai/status/` (with a Bearer JWT) returns `{"configured": true, "model": "gemini-2.5-flash"}`, and prompts in **Karigor AI Chat** persist and return live Gemini responses.

---

### 3. Configure Real SMTP / Gmail App Password — Optional (Live Inbox OTP Emails)
1. **Why it is necessary:** Sending registration, new-device verification, and password-reset OTPs to real user email inboxes requires private SMTP credentials. In local dev, when `EMAIL_HOST_USER` and `EMAIL_HOST_PASSWORD` are blank, OTPs automatically print in the backend terminal console and dev hints.
2. **Exact location / website:**
   - Google Account App Passwords: https://myaccount.google.com/apppasswords (or your SMTP provider's dashboard)
   - Local backend config file: `karigor_backend/.env`
3. **Exact steps:**
   - Enable 2-Step Verification on your Google account and generate a 16-character App Password.
   - Add or uncomment these lines in `karigor_backend/.env`:
     ```env
     EMAIL_HOST=smtp.gmail.com
     EMAIL_PORT=587
     EMAIL_USE_TLS=True
     EMAIL_HOST_USER=your_email@gmail.com
     EMAIL_HOST_PASSWORD=your_16_char_app_password
     DEFAULT_FROM_EMAIL=your_email@gmail.com
     ```
   - Restart the backend server.
4. **Expected result:** Django switches automatically from `console.EmailBackend` to `smtp.EmailBackend` and delivers 6-digit OTP emails to real inboxes.

---

### 4. Supply PostgreSQL Credentials — Optional (Only If Switching from SQLite to PostgreSQL)
1. **Why it is necessary:** Local development defaults safely to SQLite (`db.sqlite3`) without needing passwords. If you want to connect Django to a real PostgreSQL instance (or migrate a server DB), your real PostgreSQL password cannot be hardcoded in the repo.
2. **Exact location / file:** `karigor_backend/.env`
3. **Exact steps:**
   - If your PostgreSQL `karigor_khoj` database still contains legacy Node.js tables (`users`, `karigor_profiles`, `job_requests`, `reviews`), back it up first before applying Django migrations (or target a clean DB name such as `karigor_khoj_v2`):
     ```powershell
     pg_dump -U postgres -d karigor_khoj -f karigor_khoj_backup.sql
     ```
   - Open `karigor_backend/.env`, add/uncomment `DB_ENGINE=postgresql`, and update `DATABASE_URL` with your real PostgreSQL credentials:
     ```env
     DB_ENGINE=postgresql
     DATABASE_URL=postgresql://postgres:YOUR_REAL_PASSWORD@localhost:5432/karigor_khoj
     ```
   - Re-run `.\setup.ps1` (or `./setup.sh`) so Django creates the database (if `psql` is available) and runs all migrations automatically.
4. **Expected result:** `manage.py check` and `manage.py migrate` complete against PostgreSQL with all tables, indexes, and 12 seeded service categories created.

---

### 5. Physical Device Testing & OS Runtime Permissions (Cannot Be Automated)
1. **Why it is necessary:** `ApiService.baseUrl` routes Android Emulator traffic to `http://10.0.2.2:8000/api` and Desktop/Web traffic to `http://localhost:8000/api` automatically, but a physical Android/iOS phone on Wi-Fi cannot reach `localhost` or `10.0.2.2`. Device OS privacy prompts (GPS and Photos) also require interactive user consent on device.
2. **Exact locations / files:**
   - Flutter launch flags (`karigor_khoj/`)
   - OS Firewall settings (port `8000`)
   - iOS bundle metadata if building for physical iPhone/iPad (`karigor_khoj/ios/Runner/Info.plist`)
3. **Exact steps:**
   - **Connect a physical phone on the same Wi-Fi:**
     - Ensure your backend listens on all interfaces (`-b 0.0.0.0 -p 8000` with `daphne`) and allow inbound TCP port `8000` in Windows Defender Firewall / macOS Firewall.
     - Find your PC's local Wi-Fi IPv4 address (e.g., `192.168.1.25`) and launch Flutter with:
       ```bash
       cd karigor_khoj
       flutter run --dart-define=API_BASE_URL=http://YOUR_PC_LAN_IP:8000/api
       ```
     - Confirm `DJANGO_ALLOWED_HOSTS` in `karigor_backend/.env` permits your PC LAN IP (default includes `localhost,127.0.0.1,10.0.2.2,*` when `DJANGO_DEBUG=True`).
   - **Accept runtime device permissions:** Grant **Location** and **Photos / Camera** permissions when prompted on first GPS lookup or image upload (Android permissions are already declared in `karigor_khoj/android/app/src/main/AndroidManifest.xml`).
   - **If building for iOS hardware:** Open `karigor_khoj/ios/Runner/Info.plist` (or Xcode **Signing & Capabilities**) and add `NSLocationWhenInUseUsageDescription`, `NSPhotoLibraryUsageDescription`, and `NSCameraUsageDescription` strings before archiving/running on a physical iPhone.
4. **Expected result:** A physical phone registers, completes OTP login, queries GPS-nearby Karigors, uploads images, and exchanges real-time WebSocket messages with your local backend.

---

### 6. Production Deployment Settings & Scaling (Production Servers Only)
1. **Why it is necessary:** Production hostnames, TLS/HTTPS (`wss://`), CORS origins, and multi-worker Redis WebSocket brokers are environment-specific infrastructure credentials. *(Note: Firebase Cloud Messaging push transport is not wired in Phases 1–5 — only `DeviceRegistration.fcm_token` storage and DB/WebSocket notifications are active — so no Firebase Console setup is required yet.)*
2. **Exact location:** Production server environment variables (`karigor_backend/.env`) and reverse proxy config (Nginx/Caddy/cloud load balancer).
3. **Exact steps:**
   - Set `DJANGO_DEBUG=False`, a unique production `DJANGO_SECRET_KEY`, explicit `DJANGO_ALLOWED_HOSTS`, explicit `CORS_ALLOWED_ORIGINS`, and your production PostgreSQL `DATABASE_URL`.
   - Terminate TLS at your reverse proxy and forward WebSocket upgrade headers (`Upgrade`, `Connection`) to Daphne for `wss://`.
   - If running **multiple** Daphne/ASGI worker processes, install `channels-redis` and set `REDIS_URL=redis://127.0.0.1:6379/0` in `karigor_backend/.env` so WebSocket broadcasts reach all workers.
4. **Expected result:** Django and Channels run securely in production over `https://` and `wss://`.
