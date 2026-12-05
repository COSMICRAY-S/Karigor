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
