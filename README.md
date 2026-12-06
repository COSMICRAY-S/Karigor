# Karigor Khoj (কারিগর খোঁজ)

**Karigor Khoj** is a full-stack on-demand service marketplace designed to connect customers with skilled local service providers (Karigors) quickly and efficiently based on GPS location, intelligent AI assistance, and service categories.

---

## 🎨 New Design & Features

The app features a culturally inspired terracotta and brass design system along with an integrated AI assistant:

### 1. **Terracotta & Brass Design Theme**
- **Palette**: Clay background (`#FBF3E7`), Terracotta accents (`#C1502E`), Brass gradients (`#C89B3C`), Slate green containers (`#3E5C55`), and clean panel styling.
- **Typography**: Bengali aesthetic with support for *Baloo Da 2* and *Hind Siliguri*.
- **Role Selection Screen**: Visual dual-card selector with seamless one-tap authentication for both Seekers and Karigors.

### 2. **Karigor AI Assistant (কারিগর খোঁজ AI)**
- **Multilingual NLP**: Understands natural conversational queries in **Bangla, English, and Banglish** (e.g., *"gas line e problem hocche"*, *"চুলা থেকে গ্যাস বের হচ্ছে"*, *"electrician দরকার"*).
- **Smart Intent & Trade Classification**: Automatically identifies service categories including Gas Line, Electrical, Plumbing, Carpentry, AC/Cooling, and Painting.
- **Budget Extraction & Safety Tips**: Detects offered budgets from conversational text and gives practical safety advice (e.g. gas leak safety precautions, circuit breaker safety) before a Karigor arrives.
- **Embedded Provider Matching**: Immediately finds and presents available online providers in the chat with a direct "অনুরোধ" (Request) button.

### 3. **1-on-1 Direct Messaging (Seeker ↔ Karigor Chat)**
- Direct chat window connecting customers and service providers.
- Quick suggestion chips (*"আপনি কখন আসতে পারবেন?"*, *"খরচ কেমন হবে?"*, *"ঠিকানা পাঠাচ্ছি"*).
- Real-time status indicators (🟢 অনলাইন / ⚪ অফলাইন).

### 4. **Service Request Bottom-Sheet Modal**
- Clean sliding bottom sheet for instant job request submission.
- Fields for work description, address location, and proposed budget in BDT (৳).
- Live validation and automatic syncing with the backend and local state.

### 5. **All Karigors Directory (Filter & Sort)**
- Category filter chips: সব ধরন, 🔥 গ্যাস লাইন, 🔌 ইলেকট্রিশিয়ান, 🚰 প্লাম্বার, 🪚 কাঠমিস্ত্রি, ❄️ এসি, 🎨 রং মিস্ত্রি.
- Dual sorting options: **🟢 সক্রিয় অবস্থা (Online status first)** and **📍 দূরত্ব (Distance)**.
- Direct action buttons on every card: **📞 কল**, **💬 চ্যাট**, and **অনুরোধ**.

### 6. **Karigor Dashboard (Job Feed & Online Switch)**
- Live online/offline toggle switch that updates provider availability in real-time.
- Incoming job requests feed with customer details, distance, description, budget, and **"সাড়া দিন" / "এড়িয়ে যান"** actions.
- Past completed jobs history and ratings breakdown.

### 7. **Profile & GPS Location Detection**
- Automatic device GPS detection via `Geolocator` with estimated fallback.
- **"আমার চ্যাটসমূহ"**: Direct access to ongoing conversations with Karigors.
- Account settings and secure logout.

### 8. **Multilingual Support (English / Bangla) & Language Switcher**
- **Top-Left Quick Switcher**: Interactive toggle pill (`[ 🌐 EN | বাং ]`) placed at the top-left corner of the Login, Role Selection / Sign-In, Registration, and Password Recovery pages for one-tap switching before or during authentication.
- **In-App Settings Screen**: Dedicated App Settings screen (`/settings`) accessible from the Profile tab in both Seeker and Karigor dashboards, featuring an interactive language selection card with active checkmarks and flags (`🇺🇸 English` / `🇧🇩 বাংলা`).
- **Individual User State Persistence**:
  - Stores each user's language preference individually in `SharedPreferences` (`user_language_<userId>`).
  - Seamlessly restores the individual user's saved language upon login, across sessions and devices.
  - Safe logout preserves stored user language preferences while clearing session auth credentials.
- **Initial English Default**: The application initializes in **English** by default, allowing effortless alternating to Bangla anytime.
- **Full Reactive Localization (`LanguageProvider` & `AppTranslations`)**:
  - All critical sections dynamically react to language changes without restarting the app:
    - Authentication, Role Selection, and Password Recovery screens.
    - Seeker Home, Promotional AI Assistant banner, and Bottom Navigation.
    - Karigor Dashboard, Online/Offline availability toggle, and Incoming Job Feed.
    - Categories (e.g. *Electrician* ↔ *ইলেকট্রিশিয়ান*, *Plumber* ↔ *প্লাম্বার*).
    - Status badges (*Pending* ↔ *অপেক্ষমান*, *Accepted* ↔ *গৃহীত*, *Completed* ↔ *সম্পন্ন*).
    - Provider cards, ratings, reviews, and distance metrics (*km away* ↔ *কিমি দূরে*).

---

## Key Backend & Full-Stack Capabilities

- **Authentication & Roles**: Customer (Seeker) and Service Provider (Karigor) registration and login with JWT and Bcrypt password hashing.
- **Location-Based Search**: Real-time GPS distance calculation (Haversine formula in PostgreSQL) to find nearby service providers within a given radius.
- **Service Request Management**: Send, accept, reject, and complete service requests with real-time status tracking.
- **Reviews & Ratings**: Customers can review and rate completed jobs; automatic calculation of provider ratings.
- **Profile Management**: Providers can update their service category, bio, and toggle online/offline availability.

---

## Technologies Used

### Frontend
- **Flutter** & **Dart**
- State Management: `Provider` & `ChangeNotifier`
- Localization: Custom reactive `LanguageProvider` & `AppTranslations` (English & Bangla with per-user persistence)
- Networking: `http` (REST API client)
- Location Services: `geolocator`, `geocoding`
- Local Storage: `shared_preferences`
- Styling: Custom Terracotta/Brass AppTheme with Material 3

### Backend
- **Django 5** & **Django REST Framework** (with SimpleJWT, `django-filter`, `django-cors-headers`, `drf-spectacular`, and Pillow)
- **PostgreSQL** (`psycopg[binary]`) / SQLite local dev fallback
- *(Legacy Express prototype files remain in `karigor_backend/` for reference during transition)*

---

## Installation and Setup

### 1. Database Setup (PostgreSQL)

Create a PostgreSQL database named `karigor_khoj`:

```sql
CREATE DATABASE karigor_khoj;
```

### 2. Backend Setup (Django REST Framework)

Navigate to `karigor_backend`, activate the virtual environment, and install dependencies:

```bash
cd karigor_backend
python -m venv venv
# Windows PowerShell:
.\venv\Scripts\Activate.ps1
# macOS/Linux:
# source venv/bin/activate
pip install -r requirements.txt
```

Configure `karigor_backend/.env` using `karigor_backend/.env.example`:

```env
DJANGO_SECRET_KEY=your_long_random_secret_key
DJANGO_DEBUG=True
DB_ENGINE=postgresql
DATABASE_URL=postgresql://postgres:YOUR_PASSWORD@localhost:5432/karigor_khoj
```

*(Omit `DB_ENGINE=postgresql` to run with local SQLite `db.sqlite3` during offline development.)*

Apply migrations and start the ASGI server (supports both HTTP REST APIs and Phase 5 WebSockets):

```bash
python manage.py migrate
# Windows PowerShell:
.\venv\Scripts\daphne.exe -b 0.0.0.0 -p 8000 config.asgi:application
# macOS/Linux:
# ./venv/bin/daphne -b 0.0.0.0 -p 8000 config.asgi:application
```

API health check: `http://localhost:8000/` | OpenAPI docs: `http://localhost:8000/api/docs/`

Run backend checks & tests:

```bash
python manage.py check
python manage.py makemigrations --check --dry-run
python manage.py test
```

### 3. Frontend Setup

Open another terminal and navigate to `karigor_khoj`:

```bash
cd karigor_khoj
flutter pub get
flutter run
```

*Note:* If running on Android Emulator, `ApiService.baseUrl` automatically routes to `http://10.0.2.2:8000/api`. On Web/Desktop, it uses `http://localhost:8000/api`. You can override it with `--dart-define=API_BASE_URL=http://YOUR_IP:8000/api`.

### 4. Authentication & Email OTP Flow

- Registration creates an unverified account and sends a 6-digit email OTP (`/api/auth/register` -> `/api/auth/verify-email`).
- In local development (`DEBUG=True` without SMTP credentials in `karigor_backend/.env`), OTPs are printed to the Django console and surfaced in the dev OTP hint.
- Login (`/api/auth/login`) enforces backend-verified device trust (`DeviceRegistration`); new or expired devices require email OTP (`/api/auth/verify-device`).

---

## Phase 4: Marketplace, Service Request & Booking System API

### 1. Public Marketplace
- `GET /api/providers?search=&category=&skill=&location=&is_online=&is_verified=&min_rating=&max_rate=&min_experience=&sort=&page=&page_size=`
  - Returns paginated non-private professional profiles (`id`, `name`, `professional_title`, `category`, `skills_detail`, `experience_years`, `hourly_rate`, `city`, `area`, `rating`, `review_count`, `is_online`, `is_verified`, `avatar_url`, `portfolio_images`, `distance`). Private `email`, `phone`, and `address_line` are omitted on public endpoints.
- `GET /api/providers/<id>` — Public Karigor detail view (without private PII).

### 2. Service Requests (Seekers & Karigor Feed)
- `GET /api/service-requests/?mine=true&status=open,pending&category=&skill=&location=&search=&is_archived=false&page=1`
  - Returns owner's requests for Seekers, or open/pending/applied/assigned requests for Karigors.
- `POST /api/service-requests/` — Create request (`title`, `description`, `category`, `required_skill`, `required_skill_name`, `address`, `city`, `area`, `latitude`, `longitude`, `budget_amount`). Status starts at `open`.
- `PATCH /api/service-requests/<id>/` — Edit an `open` or `pending` request (owner only).
- `POST /api/service-requests/<id>/images/` & `DELETE /api/service-requests/<id>/images/<image_id>/` — Attach/remove optional problem photos (`multipart/form-data`, owner only).
- `GET /api/service-requests/<id>/applications/` — List all applicants (owner only; returns `403` for non-owners).
- `POST /api/service-requests/<id>/apply/` — Karigor submits an application (`proposed_amount`, `message`, `estimated_duration`). Prevents duplicate active applications and transitions `open` -> `pending`.
- `POST /api/service-requests/<id>/{start,complete,cancel,archive,unarchive}/` & `DELETE /api/service-requests/<id>/` — Workflow progress transitions (`booked` -> `in_progress` -> `completed` / `cancelled`) and retention management.

### 3. Applications & Concurrency-Safe Bookings
- `GET /api/service-applications/` — Lists a Karigor's own applications or applicants on a Seeker's own requests.
- `POST /api/service-applications/<id>/accept/` — Owner selects 1 Karigor atomically (`transaction.atomic`, `select_for_update`, conditional update, and DB constraint `uniq_sr_single_accepted_app`): transitions request to `booked`, accepts chosen application, rejects all other `pending` applications, creates a confirmed `Booking`, initializes a `Conversation`, and dispatches notifications.
- `POST /api/service-applications/<id>/reject/` — Owner rejects a pending applicant.
- `POST /api/service-applications/<id>/cancel/` — Karigor withdraws their own pending application.
- `GET /api/bookings/`, `GET /api/bookings/<id>/`, `POST /api/bookings/<id>/{start,complete,cancel,review}/` — Participant booking tracking and verified review submission.

---

## Phase 5: Persistent Chat System & Google Gemini AI Integration

### 1. Seeker–Karigor Messaging (REST + WebSockets + Polling Fallback)
- `GET /api/conversations/` — List authenticated user's conversations with `last_message_text`, `last_message_at`, linked `service_request` / `booking`, and `unread_count`.
- `GET /api/conversations/unread-count/` — Total unread message count across all conversations.
- `POST /api/conversations/start/` — Create or reuse conversation (`karigor_id` / `seeker_id` / `participant_id`, plus optional `service_request`, `booking`, `booking_request`).
- `GET /api/conversations/<id>/messages/?ordering=-created_at&page=1&page_size=25` or `?after_id=<id>` — Paginated history (older message loading) and incremental polling sync.
- `POST /api/conversations/<id>/messages/` — Send persistent message (supports idempotent `client_message_id`) and trigger Channels broadcast + notification.
- `POST /api/conversations/<id>/mark-read/` — Mark incoming messages read and broadcast read receipt.
- WebSockets (via ASGI Daphne): `ws/conversations/<conversation_id>/?token=<jwt>` and `ws/inbox/?token=<jwt>`. Run ASGI locally with:
  `.\venv\Scripts\daphne.exe -b 0.0.0.0 -p 8000 config.asgi:application`

### 2. Google Gemini AI Assistant (`google-genai`)
- Backend-only integration via `GEMINI_API_KEY` and configurable `GEMINI_MODEL` (default `gemini-2.5-flash`) in `karigor_backend/.env`.
- `GET /api/ai/status/` — Check whether Gemini is configured (`configured`, `model`).
- `GET/POST /api/ai/conversations/` & `GET/PATCH/DELETE /api/ai/conversations/<id>/` — Create, list, continue, or delete persistent AI conversations (user-isolated).
- `POST /api/ai/conversations/<id>/{archive,unarchive}/` — Archive/unarchive AI conversations.
- `GET/POST /api/ai/conversations/<id>/messages/` & `POST /api/ai/assist` — Send English/Bangla prompts to Gemini with stored conversation context, rate limiting, live provider recommendations, safety tips, and service-request drafting hints.

---

## Phase 6: Location Management & Bangla/English Localization

### 1. Bangladesh Administrative Locations & Auto Detect
- Offline + backend Bangladesh hierarchy covering all **8 Divisions**, **64 Districts**, and **Upazilas / Metropolitan Thanas** (`GET /api/locations/administrative/`).
- Dependent **Division → District → Upazila → Area → Optional Detailed Address** selection with strict backend validation.
- Privacy-first **Auto Detect** (`POST /api/locations/reverse-geocode/` via OpenStreetMap Nominatim + device `geocoding` with offline BD district centroid fallback): reads foreground GPS once on user tap and displays a confirmation dialog before saving.
- **Privacy Controls**: `UserLocation` allows manual locations without coordinates, `POST /api/locations/clear-gps/` removes coordinates while keeping administrative area, and public endpoints (`ProviderPublicSerializer` and non-participant `ServiceRequestSerializer`) omit private street addresses and raw coordinates.
- Location filtering (`division`, `district`, `upazila`, `area`, plus optional `lat`/`lng`/`radius`) supported on both `GET /api/providers` and `GET /api/service-requests/`.

### 2. Full Bangla / English Localization & Cross-Device Sync
- Separate translation resources (`lib/l10n/translations_en.dart`, `lib/l10n/translations_bn.dart`) paired with `flutter_localizations` + `intl` delegates (`en` and `bn`).
- Instant UI language switching preserving user names, bios, service requests, chat logs, and AI conversation history.
- Cross-device persistence via `User.preferred_language` (`PATCH /api/auth/me` & `LanguageProvider.onUserChanged`), restoring the user's saved language after logout/login or new-device login.

---

## Phase 7: Complete UI/UX Redesign & Responsive Visual System

- **Design Tokens (`lib/theme/app_theme.dart`)**: Unified `AppColors`, `AppSpacing`, `AppRadius`, `AppTextStyles`, and `AppTheme.lightTheme` covering Material 3 buttons, inputs, cards, chips, dialogs, bottom sheets, and navigation bars.
- **Reusable UI Components (`lib/widgets/app_components.dart`, `service_cards.dart`, `provider_card.dart`)**: `ResponsiveContentFrame`, `AppSectionHeader`, `AppSurfaceCard`, `AppStatusBadge`, `AppLoadingState`, `AppEmptyState`, `AppErrorState`, `showAppConfirmDialog`, `ServiceRequestSummaryCard`, and `BookingSummaryCard`.
- **Responsive Role-Based Navigation Shells**:
  - **Seeker**: `Home`, `Explore Karigors`, `Service Requests`, `Bookings`, `Messages`, `Profile`.
  - **Karigor**: `Dashboard`, `Find Service Requests`, `My Services`, `Bookings`, `Messages`, `Profile`.
  - Uses bottom `NavigationBar` + `NavigationDrawer` on phones (`< 720dp`) and 6-destination `NavigationRail` on tablets/desktop (`>= 720dp`).
- **Consistency & Accessibility**: Clean vector Material icons across dashboards and AI chat, reduced-motion support (`MediaQuery.disableAnimationsOf`), non-overflowing flex/wrap layouts on `320dp+` phones and tablets, and complete EN/BN parity across all redesigned screens.
