# Cairo Auto Shield — Project Progress & Handoff Log

**Date:** 29 December 2026  
**Repo:** https://github.com/Raafat205/carinsurance  
**Stack:** Flutter (`material_ui`, `flutter_riverpod` 3) + Firebase (Spark) + Vercel Node.js (`server/`) + Cloudinary + OpenStreetMap / OSRM + `sqflite`

---

## 1. Completed Phases (All 8 Built & Tested)

### Core Phases (1–5)
- **Phase 1 — Project Setup, Theme, Firebase, Rules & Seed:**
  - Scaffolded Android Flutter project (`com.carinsurance.demo`) using `package:material_ui/material_ui.dart` and `flutter_riverpod` 3 (`Notifier` / `AsyncNotifier`).
  - Built light & dark Material 3 themes (`lib/core/theme/app_theme.dart`), shared loading/empty/error views (`lib/core/widgets/state_views.dart`), error mapping (`lib/core/errors/app_exception.dart`), and editable yearly plans (`lib/core/config/app_config.dart`: Basic EGP 3,000, Standard EGP 6,000, Premium EGP 10,000).
  - Created role-based gate (`lib/features/auth/presentation/role_gate.dart`) for `customer`, `company`, and `truck`.
  - Authored strict Firestore rules (`firestore.rules`) and seed script (`server/scripts/seed.js`).

- **Phase 2 — Vercel Server, Registration, Vehicle Details, Plans & Company Approval:**
  - Built Vercel Node 22 serverless helpers (`server/lib/firebase.js`, `server/lib/http.js`, `server/lib/plans.js`) and endpoints:
    - `POST /api/register`
    - `POST /api/cloudinary-sign`
    - `POST /api/applications/photos`
    - `POST /api/applications/approve`
    - `POST /api/applications/reject`
  - Built 3-step customer registration wizard (`lib/features/application/presentation/register_wizard_screen.dart`), customer status screen (`pending` / `approved_awaiting_payment` / `rejected`), and company application review (`lib/features/application/presentation/company_applications_screen.dart`).

- **Phase 3 — Emails, Mock Payment, Insurance ID Login & Profile:**
  - Added Nodemailer mailer (`server/lib/mailer.js`) for payment links, rejections, Insurance IDs, and password resets.
  - Added `PAYMENT_MODE=mock` checkout & idempotent callback (`server/api/payments/create.js`, `page.js`, `callback.js`) that generates a unique `INS-XXXXXXXX` ID once.
  - Added `POST /api/login` (`server/api/login.js`) using Firebase Auth REST `accounts:signInWithPassword`, custom tokens, generic errors (never exposing email), and Firestore-backed rate limiting (`loginRateLimits`).
  - Added `POST /api/password-reset` (`server/api/password-reset.js`) and Insurance ID / Email login toggle (`lib/features/auth/presentation/login_screen.dart`).
  - Added customer address completion (`lib/features/profile/presentation/customer_profile_screen.dart`).

- **Phase 4 — Accident Reporting, Drafts, Status Flow & History:**
  - Built `sqflite` local draft storage (`lib/features/accidents/data/accident_draft_db.dart`) that auto-saves, offers restore on reopen, and deletes after submit.
  - Built accident report screen (`lib/features/accidents/presentation/report_accident_screen.dart`) with GPS, adjustable OSM pin, reverse geocoding, date/time, and up to 4 Cloudinary photos.
  - Enforced strict state transitions on the server (`server/lib/accident_flow.js`, `create.js`, `assign.js`, `status.js`) with timestamped `statusHistory`:
    `submitted` → `accepted`/`declined` → `truck_on_way` → `to_mechanic` → `being_fixed` → `ready_for_pickup` → `completed`.
  - Built role dashboards (`customer_home_screen.dart`, `company_dashboard_screen.dart`, `truck_dashboard_screen.dart`, `accident_detail_screen.dart`).

- **Phase 5 — Documentation:**
  - Documented full setup, env vars, seed accounts, and demo walkthrough in `README.md`.

### Extended Phases (6–8)
- **Phase 6 — Live Truck Tracking & OSRM Routes:**
  - Added Android foreground service using `flutter_foreground_task` (`lib/features/tracking/data/truck_location_service.dart` + `AndroidManifest.xml` permissions/service) publishing truck GPS every ~5s / 5m movement to `liveLocations/{accidentId}` during `truck_on_way` and `to_mechanic`.
  - Added OSRM route + ETA fetching (`lib/features/tracking/data/osrm_service.dart`) throttled to max 1 request/60s or off-route (> 80m), never > 1 req/sec, with fallback to markers if routing fails.
  - Added animated live map (`lib/features/tracking/presentation/live_tracking_map.dart`) with OSM attribution.

- **Phase 7 — Push Notifications (FCM):**
  - Added server multicast push triggers (`server/lib/push.js`) on new applications, approvals/rejections, new accidents, truck assignments, and status changes.
  - Added client token registration/cleanup on sign-out and notification tap navigation (`lib/features/notifications/data/push_notification_service.dart`).

- **Phase 8 — Extra Tests & Paymob Test Mode:**
  - Added Paymob test-mode checkout and SHA-512 HMAC callback verification (`server/lib/paymob.js`).
  - Added server tests (`server/tests/accident_flow.test.js`) and expanded Flutter tests (`test/widget_test.dart`).

---

## 2. Verification Results
- `flutter analyze`: **0 issues**
- `flutter test`: **5/5 tests passed**
- `node --test server/tests/accident_flow.test.js`: **3/3 tests passed**

---

## 3. Environment & Setup Progress So Far

### Completed Locally
- `android/app/google-services.json` copied and matched to `applicationId = "com.carinsurance.demo"` in `android/app/build.gradle.kts` with `com.google.gms.google-services` Gradle plugin configured.
- `server/serviceAccountKey.json` placed locally (gitignored) and `npm run seed` executed successfully:
  - **Company:** `company@carinsurance.demo` / `Company123!`
  - **Truck 1:** `truck1@carinsurance.demo` / `Truck123!`
  - **Truck 2:** `truck2@carinsurance.demo` / `Truck123!`
  - **Mechanic Shops:** Nasr City Auto Care, Maadi Motors Workshop, Dokki Express Garage
- Project pushed to `https://github.com/Raafat205/carinsurance` (`main` branch), with all secrets gitignored.

### Remaining Checklist (Before `flutter run`)
1. **Firebase Console:** Publish `firestore.rules` in Firestore → Rules and confirm Email/Password Auth is enabled.
2. **Vercel (`server/` root directory):** Deploy and set Environment Variables:
   - `GMAIL_USER` = `icar89175@gmail.com`
   - `GMAIL_APP_PASSWORD` = *(16-letter Google App Password from `icar89175@gmail.com` — not the main Gmail login password)*
   - `FIREBASE_SERVICE_ACCOUNT_JSON` = *(contents of `server/serviceAccountKey.json`)*
   - `FIREBASE_WEB_API_KEY` = *(Firebase Console → Project Settings → General)*
   - `CLOUDINARY_CLOUD_NAME`, `CLOUDINARY_API_KEY`, `CLOUDINARY_API_SECRET`
   - `PAYMENT_MODE` = `mock`
   - `PUBLIC_BASE_URL` = *(deployed Vercel URL)*
3. **Local `.env` (public values only):**
   - `API_BASE_URL` = *(deployed Vercel URL)*
   - `CLOUDINARY_CLOUD_NAME` = *(Cloudinary cloud name)*
   - `CLOUDINARY_API_KEY` = *(Cloudinary API key)*
   - `OSM_USER_AGENT` = `CarInsuranceDemoApp/1.0 (student-project)` *(already set)*
4. **Run on Android:** `flutter run`
