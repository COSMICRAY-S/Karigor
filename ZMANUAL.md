# Karigor Khoj — Manual Setup & Operations Guide (`ZMANUAL.md`)

> This file tracks all manual setup, configuration, database, and verification steps across development phases. Never delete or overwrite prior phase entries; append or update with clear change notes.

---

## Phase 1: Project Audit & Development Planning

**Status:** Completed (Read-only inspection; no code or database changes made)

**No additional manual setup required for this phase.**

### Baseline Environment Notes (Observed in Repository)

1. **Architecture Clarification Needed Before Phase 2**
   - The current `karigor_backend/` directory runs on **Node.js + Express (`^4.18.2`) + PostgreSQL (`pg ^8.11.3`)**, not Django REST Framework (DRF), even though root `.gitignore` contains `# Django / Python` entries.
   - Before starting Phase 2, confirm whether Phase 2 should:
     - **Option A:** Build/migrate `karigor_backend/` to **Django REST Framework + PostgreSQL** (matching the DRF target architecture while keeping the existing PostgreSQL schema/API contracts), or
     - **Option B:** Continue extending the existing **Node.js + Express + PostgreSQL** backend.

2. **Existing Local Run Commands (Reference Only — Unchanged from `README.md`)**
   - **PostgreSQL Database (`karigor_khoj`):**
     - File location: `karigor_backend/schema.sql`
     - Command to initialize schema on a new DB:
       ```bash
       psql -U postgres -d karigor_khoj -f karigor_backend/schema.sql
       ```
   - **Backend (`karigor_backend`):**
     - Config file: `karigor_backend/.env` (template at `karigor_backend/.env.example`)
     - Security note: Ensure `karigor_backend/.env` is never committed to git and replace default/weak `JWT_SECRET` values before any shared or production deployment.
     - Commands:
       ```bash
       cd karigor_backend
       npm install
       npm run dev
       ```
     - Expected result: API responds at `http://localhost:3000/` with JSON `{ "message": "Karigor Khoj API চালু আছে ✅", "version": "1.0" }`.
   - **Frontend (`karigor_khoj`):**
     - Config file: `karigor_khoj/pubspec.yaml`, API base URL in `karigor_khoj/lib/services/api_service.dart` (`http://10.0.2.2:3000/api` for Android emulator, `http://localhost:3000/api` for Web/Desktop).
     - Commands:
       ```bash
       cd karigor_khoj
       flutter pub get
       flutter analyze
       flutter test
       flutter run
       ```
     - Note for physical Android devices: Update `ApiService.baseUrl` in `karigor_khoj/lib/services/api_service.dart` (or inject via `--dart-define`) to your host machine's LAN IP.


---

## Phase 2: Django Backend and Database Development

**Status:** Completed

### 1. Environment Variables (`karigor_backend/.env`)

Update or create `karigor_backend/.env` based on `karigor_backend/.env.example`:

```env
DJANGO_SECRET_KEY=replace_with_a_strong_random_secret_key
DJANGO_DEBUG=True
DJANGO_ALLOWED_HOSTS=localhost,127.0.0.1,10.0.2.2
DB_ENGINE=postgresql
DATABASE_URL=postgresql://postgres:YOUR_PASSWORD@localhost:5432/karigor_khoj
JWT_ACCESS_DAYS=7
JWT_REFRESH_DAYS=30
MAX_UPLOAD_IMAGE_SIZE_MB=5
```

> **Note:** Leave `DB_ENGINE` unset (or set `DB_ENGINE=sqlite`) if PostgreSQL is not running locally; Django will use `karigor_backend/db.sqlite3` automatically for local development.

### 2. Python Virtual Environment & Dependencies

- **Location:** `karigor_backend/venv`
- **Commands (Windows PowerShell):**
  ```powershell
  cd karigor_backend
  .\venv\Scripts\python.exe -m pip install -r requirements.txt
  ```

### 3. Manual SQL Operations (PostgreSQL Setup)

If setting up a fresh PostgreSQL database for Django:

```sql
CREATE DATABASE karigor_khoj;
```

> **Important Database Safety Note:** If your PostgreSQL database already contains tables from the legacy Node.js `schema.sql` (`users`, `karigor_profiles`, `job_requests`, `reviews`), back up the database with `pg_dump` before migrating, or point Django to a clean database (`karigor_khoj_v2`) and copy existing rows rather than dropping or overwriting live tables.

```powershell
pg_dump -U postgres -d karigor_khoj -f karigor_khoj_backup.sql
```

### 4. Required Migration Commands

Run inside `karigor_backend`:

```powershell
.\venv\Scripts\python.exe manage.py makemigrations --check --dry-run
.\venv\Scripts\python.exe manage.py migrate
```

- **Expected result:** Migrations for `accounts`, `profiles` (including `0002_seed_categories_and_skills` seeding 12 bilingual service categories and skills), `bookings`, `messaging`, `ai_assistant`, `notifications`, `token_blacklist`, `admin`, `auth`, `contenttypes`, and `sessions` apply cleanly without errors.

### 5. Optional Admin User Creation

```powershell
.\venv\Scripts\python.exe manage.py createsuperuser
```

### 6. Verification Procedures

Run inside `karigor_backend`:

```powershell
.\venv\Scripts\python.exe manage.py check
.\venv\Scripts\python.exe manage.py makemigrations --check --dry-run
.\venv\Scripts\python.exe manage.py test -v 2
.\venv\Scripts\python.exe manage.py runserver 0.0.0.0:8000
```

- **Expected results:**
  - `manage.py check`: `System check identified no issues (0 silenced).`
  - `manage.py makemigrations --check --dry-run`: `No changes detected`
  - `manage.py test -v 2`: All 12 API tests pass (`OK`).
  - `GET http://localhost:8000/` returns `{"message": "Karigor Khoj API চালু আছে ✅", "version": "2.0"}` and Swagger UI is available at `http://localhost:8000/api/docs/`.
