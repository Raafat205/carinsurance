# Cairo Auto Shield — Car Insurance Mobile App

Flutter + Firebase (Spark) + Vercel Node.js serverless backend for car insurance applications, accident claims, tow-truck dispatch, and live tracking.

## Phase Progress
- [x] **Phase 1:** Project setup, `material_ui` theme (light/dark), Firebase config, role-based shells (`customer`, `company`, `truck`), `firestore.rules`, and `server/scripts/seed.js`.
- [x] **Phase 2:** Server API (`register`, `cloudinary-sign`, `applications/photos`, `applications/approve`, `applications/reject`), 3-step customer registration wizard, `pending`/`rejected` status screen, and company applications review.
- [x] **Phase 3:** Nodemailer emails (payment link, rejection, Insurance ID), `PAYMENT_MODE=mock` checkout page & idempotent callback, `POST /api/login` (Firebase Auth REST + custom token + Firestore rate-limiting), password reset, and customer address completion.
- [x] **Phase 4:** Accident reporting (GPS + adjustable OSM pin, date/time, up to 4 Cloudinary photos, `sqflite` draft save/restore/delete), strict server-enforced status flow, company truck & mechanic assignment, and history for all 3 roles.
- [x] **Phase 5:** Complete README covering every service, environment variable, deployment, and seed account.
- [x] **Phase 6:** Live truck tracking (`flutter_foreground_task` Android foreground service writing every ~5s / 5m movement to `liveLocations/{accidentId}`), smoothly animated truck marker, OSRM routing & ETA (max 1 req/60s or off-route), and OSM attribution.
- [x] **Phase 7:** FCM push notifications (`server/lib/push.js` triggers on applications, approvals/rejections, accidents, truck assignments, and status changes; device tokens stored per user, removed on logout, and tap-to-open target screen).
- [x] **Phase 8:** Extra tests (`server/tests/accident_flow.test.js` & expanded `test/widget_test.dart`) + Paymob test mode (`PAYMENT_MODE=paymob` with SHA-512 HMAC callback verification).

---

## 1. Accounts & Services Setup (All Free, No Card)

### A. Firebase (Spark Plan)
1. Go to [Firebase Console](https://console.firebase.google.com/) and create a project.
2. Enable **Authentication → Sign-in method → Email/Password**.
3. Enable **Firestore Database** (start in production mode).
4. Deploy `firestore.rules` from the repo root (in Firebase Console → Firestore → Rules, or via `firebase deploy --only firestore:rules`).
5. Add an **Android app** with package name `com.carinsurance.demo`, download `google-services.json`, and place it at:
   - `android/app/google-services.json` *(gitignored, never commit)*.
6. Copy your **Web API Key** from **Project Settings → General** (`FIREBASE_WEB_API_KEY`).
7. Generate a **Service Account JSON** from **Project Settings → Service Accounts → Generate new private key**.
   - For local seeding, save it as `server/serviceAccountKey.json` *(gitignored)*.
   - For Vercel, paste the JSON string into `FIREBASE_SERVICE_ACCOUNT_JSON`.

### B. Dedicated Gmail (App Password for `nodemailer`)
1. Create or pick a dedicated Gmail account.
2. Enable **2-Step Verification** on the Google account.
3. Create an **App Password** (Google Account → Security → App passwords) and copy the 16-character password.

### C. Cloudinary (Free Plan)
1. Sign up at [Cloudinary](https://cloudinary.com/) (free tier, no card).
2. From the Dashboard, copy:
   - `CLOUDINARY_CLOUD_NAME`
   - `CLOUDINARY_API_KEY`
   - `CLOUDINARY_API_SECRET` *(server only)*

### D. Vercel (Hobby Plan)
1. Install Vercel CLI (`npm i -g vercel`) or connect the repo in the Vercel dashboard with **Root Directory** set to `server`.
2. Add these **Environment Variables** in Vercel Project Settings:
   - `FIREBASE_SERVICE_ACCOUNT_JSON` — full service account JSON string
   - `FIREBASE_WEB_API_KEY` — Firebase Web API Key
   - `GMAIL_USER` — dedicated Gmail address
   - `GMAIL_APP_PASSWORD` — 16-char Gmail app password
   - `CLOUDINARY_CLOUD_NAME` — Cloudinary cloud name
   - `CLOUDINARY_API_KEY` — Cloudinary API key
   - `CLOUDINARY_API_SECRET` — Cloudinary API secret
   - `PAYMENT_MODE` — `mock` (or `paymob` for Paymob test mode)
   - `PAYMOB_API_KEY`, `PAYMOB_INTEGRATION_ID`, `PAYMOB_IFRAME_ID`, `PAYMOB_HMAC_SECRET` *(only needed when `PAYMENT_MODE=paymob`)*
   - `PUBLIC_BASE_URL` — your Vercel deployment URL (e.g. `https://your-app.vercel.app`)

---

## 2. App Environment Variables (`.env`)
Copy `.env.example` to `.env` in the repo root (`.env` holds **public** values only; never put secrets here):
```env
API_BASE_URL=https://your-app.vercel.app
CLOUDINARY_CLOUD_NAME=your_cloud_name
CLOUDINARY_API_KEY=your_cloudinary_api_key
OSM_USER_AGENT=CarInsuranceDemoApp/1.0 (student-project)
```

---

## 3. Seed Demo Accounts & Mechanic Shops
```bash
cd server
npm install
npm run seed
```
Seeded login credentials (sign in via the **Email** tab):
- **Company:** `company@carinsurance.demo` / `Company123!`
- **Truck 1:** `truck1@carinsurance.demo` / `Truck123!`
- **Truck 2:** `truck2@carinsurance.demo` / `Truck123!`

Seeded mechanic shops (`mechanicShops` collection):
- `nasr_city_auto` — Nasr City Auto Care (`30.0561, 31.3301`)
- `maadi_motors` — Maadi Motors Workshop (`29.9602, 31.2569`)
- `dokki_garage` — Dokki Express Garage (`30.0385, 31.2119`)

---

## 4. Run & Test
```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

### End-to-End Demo Walkthrough
1. **Register Customer:** Tap *New Customer? Apply for Insurance* → fill personal info, vehicle details, optional photos, and plan → submit.
2. **Approve Application:** Sign in as `company@carinsurance.demo` (Email tab) → *Applications* tab → *Approve* (emails mock payment link).
3. **Mock Payment & Insurance ID:** Open the emailed payment link → click *Confirm Mock Payment* → Insurance ID (`INS-XXXXXXXX`) is emailed.
4. **Customer Login & Profile:** Sign in via the **Insurance ID** tab → enter home address to complete profile.
5. **Report & Resolve Accident:** Customer reports an accident (GPS/map pin, description, photos) → Company accepts & assigns Truck + Mechanic → Truck taps *Start Driving to Accident* (`truck_on_way`) and *Picked Up — Heading to Mechanic* (`to_mechanic`) → Company advances through *Being Fixed* → *Ready for Pickup* → *Completed*.
