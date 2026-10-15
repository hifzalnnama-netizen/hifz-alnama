# Hifz Al-Na'ma

Surplus-food app that connects **restaurants**, **charities** and **individuals**.
Al-Baha University, CS Graduation Project. Full requirements: [REQUIREMENTS.md](REQUIREMENTS.md).

| Part             | Folder                                            | Tech                        |
| ---------------- | ------------------------------------------------- | --------------------------- |
| Mobile / web app | [`app/`](app/)                                   | Flutter (Android, iOS, Web) |
| API              | [`backend/`](backend/)                           | Python 3.12 + FastAPI       |
| Database         | [`backend/db/schema.sql`](backend/db/schema.sql) | MySQL 8.4                   |

The backend runs inside Docker, so it behaves the same on every computer.
Google AI and Google Maps are optional. Without keys the app uses built-in offline versions.

---

## 1. Run the backend (any computer: Windows, macOS, Linux)

Needs only **Docker Desktop** ([https://www.docker.com/products/docker-desktop/](https://www.docker.com/products/docker-desktop/)).

```bash
docker compose up -d --build
```

Run it from this folder. The first start downloads MySQL and Python and takes a few minutes.

Check it works: open [http://localhost:8000/health](http://localhost:8000/health), which should show `{"status":"ok",...}`.
All endpoints with a "Try it out" button: [http://localhost:8000/docs](http://localhost:8000/docs).

Stop: `docker compose down` (data is kept). Delete all data: `docker compose down -v`.

### Demo accounts (created automatically)

| Role                           | Sign in with                  | Password        |
| ------------------------------ | ----------------------------- | --------------- |
| Restaurant                     | `demo@albaha-restaurant.sa` | `Demo@12345`  |
| Charity                        | license `CH-1001`           | `Demo@12345`  |
| Individual                     | `0500000001`                | `Demo@12345`  |
| Admin                          | `admin@hifz.sa`             | `Admin@12345` |
| Restaurant (waiting for admin) | `pending@albaha-bakery.sa`  | `Demo@12345`  |
| Charity (waiting for admin)    | license `CH-2002`           | `Demo@12345`  |

Four demo meals are placed around Al-Baha and are re-created whenever they have all expired.
OTP, email-confirmation and password-reset codes appear on screen as "وضع التجربة" while `DEV_MODE=true`, because no SMS provider is connected.
A new restaurant confirms its corporate email with such a code before it appears in the admin's verification queue (FR-1).

After editing `backend/db/schema.sql`, run `docker compose down -v` once so the database is created again.

### Run the acceptance tests (TC-1 … TC-7)

```bash
docker compose exec api pytest -v
```

The tests use a separate `hifz_test` database, so demo data is not touched.

---

## 2. Run the app

Needs the **Flutter SDK** ([https://docs.flutter.dev/get-started/install](https://docs.flutter.dev/get-started/install)). Check with `flutter doctor`.

```bash
cd app
flutter pub get
```

Then pick a device:

| Device                     | Command                   | Server address in the app                                  |
| -------------------------- | ------------------------- | ---------------------------------------------------------- |
| Chrome (fastest for demos) | `flutter run -d chrome` | `http://localhost:8000` (default)                        |
| Android emulator           | `flutter run`           | `http://10.0.2.2:8000` (default)                         |
| iOS simulator (Mac)        | `flutter run`           | `http://localhost:8000` (default)                        |
| Real phone (same Wi-Fi)    | `flutter run`           | `http://<PC IP>:8000`, e.g. `http://192.168.1.10:8000` |

The first screen matches the mock-up (Figure 5.3), so two options are hidden there:

- **Long-press the name "حفظ النعمة"** to change the server address.
- **Long-press the logo** to open the admin login.
  On a real phone, find the PC's IP with `ipconfig` (Windows) or `ifconfig` (macOS/Linux).
  If the phone cannot connect, allow port 8000 in the PC firewall.

Build an Android APK to install on any phone:

```bash
flutter build apk --release --dart-define=API_URL=http://192.168.1.10:8000
```

The file is created at `app/build/app/outputs/flutter-apk/app-release.apk`.

---

## 3. Optional: real Google services

Copy `.env.example` to `.env`, fill in the keys, then run `docker compose up -d` again.

| Feature                       | Setting                                                                                                                                                             | Without it                                                                                                            |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| AI food recognition (FR-2)    | `AI_MODE=gemini` + `GEMINI_API_KEY`, or `AI_MODE=vertex` + `GOOGLE_CLOUD_PROJECT`                                                                           | `mock`: a fixed fake answer per photo. Some photos come back with low confidence, which shows the manual-entry flow |
| Road routes (FR-8)            | `GOOGLE_MAPS_API_KEY` with the **Routes API** enabled                                                                                                       | Nearest-stop-first order, straight lines, ~30 km/h estimate                                                           |
| Google / Apple sign-in (FR-9) | `GOOGLE_CLIENT_IDS`, `APPLE_CLIENT_IDS` + the `google_sign_in` / `sign_in_with_apple` packages in the app                                                   | The buttons show "not configured". OTP sign-in works                                                                  |
| Codes by email                | `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASS`, `SMTP_FROM` (Brevo: `smtp-relay.brevo.com`, port 587, the SMTP login + SMTP key, a verified sender) | Codes are only shown on screen in `DEV_MODE`                                                                        |

Map tiles come from OpenStreetMap, so the app needs no Maps key to show maps.

---

## 4. How the code is organised

```
backend/app/
  main.py              API gateway: one FastAPI app, one router per service
  routers/auth.py      Auth & authorization (register, login, OTP, OAuth, reset)
  routers/meals.py     Meal listing & lifecycle (scan, commit, nearby, atomic reserve, withdraw)
  routers/orders.py    Routes, driver, delivery status, cancel, rating
  routers/notifications.py
  routers/admin.py     Verification queue, users, impact analytics
  services/ai.py       AI ingestion (mock / Gemini / Vertex AI)
  services/maps.py     Distance + route optimization (local / Google Routes)
  security.py          bcrypt, JWT, role checks
  db.py                MySQL connection helper
backend/db/schema.sql  All tables (3NF)
backend/tests/         Acceptance tests from Table 6.1
docs/                  The report, the presentation and the figures the code comments refer to

app/lib/
  main.dart, api.dart, theme.dart, widgets.dart, location.dart, constants.dart
  screens/splash_screen.dart          Figure 5.3
  screens/auth/                       Login (Figures 5.4–5.6), sign-up, OTP, reset, pending
  screens/donor/                      My meals + "Add Meal with AI Scan"
  screens/receiver/                   Nearby meals map, my orders, route
  screens/admin/                      Verifications, users, analytics
  screens/common/                     Notifications, profile
```

### Design decisions (differences from the report)

| Report                     | Implementation                                                                                 | Why                                                       |
| -------------------------- | ---------------------------------------------------------------------------------------------- | --------------------------------------------------------- |
| Separate microservices     | One FastAPI app, one router per service                                                        | Same separation, much simpler to run (REQUIREMENTS §7)   |
| `Meals.Rest_ID`          | `Meals.Owner_User_ID` + per-meal location                                                    | Individuals can donate too (FR-10)                        |
| `Orders.Charity_ID`      | `Orders.Requester_User_ID`                                                                   | Individuals can request meals (UC-4)                      |
| `Coverage_Area GEOMETRY` | Center point + `Coverage_Radius_KM`                                                          | Easy to enter in the app, same result for the pilot       |
| Real-time push             | App checks `/notifications` every 15 s                                                       | No Firebase setup needed. The delay is at most 15 seconds |
| Google Maps tiles          | OpenStreetMap tiles in the app, Google Routes on the server                                    | Works without a key on every device                       |
| `EXPIRED` status         | Set automatically before every meals query                                                     | No background job needed                                  |
| Server messages            | Error texts are Arabic on the server                                                           | The UI is Arabic only, so no translation table in the app |
| Sample screens             | Admin dashboard, PDF report, register and donation screens follow the presentation (`docs/`) | Same look the committee saw                               |

Atomic reservation (FR-7, TC-3) is a single SQL update in [`routers/meals.py`](backend/app/routers/meals.py):

```sql
UPDATE Meals SET Status='RESERVED'
WHERE Meal_ID=? AND Status='AVAILABLE' AND Expiry_Time > UTC_TIMESTAMP()
```

If two charities press "reserve" at the same moment, MySQL locks the row, so only one update changes it.
The other gets 0 affected rows and the message "Meal is no longer available".

---

## 5. Before going live

- Set `DEV_MODE=false`, a long random `JWT_SECRET` and a new `ADMIN_PASSWORD` in `.env`.
- Put the API behind HTTPS (e.g. Nginx or Caddy with Let's Encrypt).
- Connect an SMS provider in `send_code()` in [`routers/auth.py`](backend/app/routers/auth.py).
