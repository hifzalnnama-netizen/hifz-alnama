# Hifz Al-Na'ma — Complete Application Requirements

> **Source of truth:** [`docs/Hifz_AlNama_FYP1_Report.docx`](docs/Hifz_AlNama_FYP1_Report.docx) (Al-Baha University, CS Graduation Project I, June 2026).
> Extracted text: [`docs/report_extracted/report_text.txt`](docs/report_extracted/report_text.txt) · Figures: [`docs/report_extracted/figures/`](docs/report_extracted/figures/)
>
> Every item references its location in the report. Items marked **[Inferred]** are not written explicitly but are required for the written requirements to actually work.

---

## 1. The App in One Paragraph

A mobile platform (Android + iOS) connecting **restaurants** that have surplus food with **charitable organizations** and **individuals**:

- A restaurant photographs its surplus → AI returns **food category + estimated quantity (kg)** → it publishes the meal with an **expiry time + GPS location**.
- A charity sees nearby meals **on a map, ranked by distance** → reserves **atomically** (never double-booked) → receives an **optimized delivery route** for its courier.
- An individual **donates homemade surplus** or discovers and requests nearby distributions.

---

## 2. Tech Stack (Project Brief, §3.3, §6.2, Table 4.3)

| Layer          | Technology                                                                |
| -------------- | ------------------------------------------------------------------------- |
| Clients        | Flutter / Dart — one codebase for Android and iOS                        |
| Backend        | Python + FastAPI (service-oriented, behind an API gateway)                |
| Database       | Cloud MySQL, normalized to 3NF                                            |
| AI             | Google Vertex AI / Vision API (food categorization + quantity estimation) |
| Maps & routing | Google Maps + Route Optimization API                                      |
| Server         | Linux cloud VM / container                                                |
| Security       | HTTPS/TLS, JWT, bcrypt, OAuth 2.0 (Google/Apple), OTP                     |
| Tools          | VS Code, Git/GitHub, GitHub Copilot, Cursor                               |

---

## 3. User Roles (§4.2, §1.5, Figures 5.3–5.6)

| Role                                                                            | Description                                                                                        | Registration / Sign-in                                                                                                                                    |
| ------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **RESTAURANT** — restaurant / food store (restaurants, hotels, caterers) | Supply node                                                                                        | Registers with**Commercial Register (CR) number** + **verified corporate email**. Signs in with username/corporate email + password (Fig 5.4) |
| **CHARITY** — charitable organization (administrators + drivers)         | Logistics node: filter, reserve, audit, deliver                                                    | Signs in with**charity license number** + password (Fig 5.5). Joins via "Submit charity membership request"                                         |
| **INDIVIDUAL** — donor / beneficiary                                     | Donates homemade surplus**or** requests nearby distributions                                 | Mobile number +**OTP**, or **Google / Apple SSO** (FR-9). Mock-up also shows phone/email + password (Fig 5.6)                                 |
| **ADMIN** — system administrator                                         | Manages users, verifies institutions, views impact analytics (FR-12, §4.2 secondary stakeholders) | **[Inferred]** internal account                                                                                                                     |

---

## 4. Functional Requirements (Table 4.1)

### 4.1 Restaurant

| ID   | Requirement                                                                                                                               |
| ---- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| FR-1 | Register and verify an account using a CR number and a verified corporate email. New accounts are**"pending verification"** (TC-1). |
| FR-2 | Capture a photo of surplus food and receive an**auto-populated food category and estimated quantity** from the AI service.          |
| FR-3 | Publish a listing with an**explicit expiry time** and a **precise GPS location**.                                             |
| FR-4 | Receive a**real-time notification** the moment a charity reserves a listing.                                                        |
| —   | User can**review and edit** the AI result before publishing (Table 4.4 step 4).                                                     |
| —   | If**AI confidence is low**, prompt for manual category and quantity entry (Table 4.4 alternative flow).                             |
| —   | Forgot password (Fig 5.4).                                                                                                                |

### 4.2 Charity

| ID   | Requirement                                                                                                                                                        |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| FR-5 | Sign in securely using an official NGO license number verified against registry data (**manual verification by admin** in this phase — §1.5 out of scope). |
| FR-6 | View available meals**on a map, ranked by distance**, and **filter by category or quantity**.                                                          |
| FR-7 | Reserve a meal**atomically** so no two organizations can claim the same listing. The loser gets "no longer available" (TC-3, Table 4.5).                     |
| FR-8 | Obtain an**optimized delivery route** for the assigned courier (TC-4).                                                                                       |
| —   | Assign a driver to an order (`Assigned_Driver`).                                                                                                                 |
| —   | Update logistics status`PENDING → EN_ROUTE → DELIVERED`.                                                                                                       |
| —   | **[Inferred]** Coverage area (`Coverage_Area GEOMETRY`) used to scope meal discovery.                                                                      |
| —   | **[Inferred]** Rate the restaurant (`Rating` column exists in schema).                                                                                     |
| —   | Submit membership request + forgot password (Fig 5.5).                                                                                                             |

### 4.3 Individual

| ID    | Requirement                                                                                |
| ----- | ------------------------------------------------------------------------------------------ |
| FR-9  | Sign in via mobile number with OTP, or Google / Apple SSO (OAuth 2.0).                     |
| FR-10 | **Donate homemade surplus**, or **discover and request nearby distributions**. |
| —    | From the use-case diagram: "Discover localized drops", "Request certified delivery".       |
| —    | Create a new individual account (Fig 5.6).                                                 |

**Note on FR-10 (donation by individuals):** explicitly stated in 5 places — Abstract, §1.4, §4.2 ("Individual Donors / Beneficiaries … donate homemade surplus"), FR-10, Table 2.1 ("Charitable + donation"). It is **missing** from the use-case diagram (Fig 4.1), the database (`Meals.Rest_ID NOT NULL`), and the test cases. It **must** be implemented.

### 4.4 All Users

| ID    | Requirement                                                                                     |
| ----- | ----------------------------------------------------------------------------------------------- |
| FR-11 | Real-time status notifications relevant to each role (reservation, delivery status change, …). |
| —    | Splash screen + user-type selection, routing to the correct interface (Fig 5.3).                |

### 4.5 Admin

| ID    | Requirement                                                                                                                   |
| ----- | ----------------------------------------------------------------------------------------------------------------------------- |
| FR-12 | Manage users,**verify institutions** (approve/reject restaurants and charities), view **basic impact analytics**. |
| —    | Suggested metrics: meals rescued, weight diverted (kg); CO₂ avoided is future work (§7.2) but cheap to add.                 |

---

## 5. State Machines (§5.1, Table 5.1, DDL)

**Meal (`Meals.Status`):**

```
AVAILABLE ──(charity reserves)──> RESERVED ──(handed over)──> DELIVERED
    │
    └──(Expiry_Time passed, not reserved)──> EXPIRED
```

- **[Inferred]** A scheduled job (or a check on every query) must move expired meals to `EXPIRED` and hide them from discovery.

**Order (`Orders.Logistics_Status`):**

```
PENDING ──> EN_ROUTE ──> DELIVERED
```

- **[Inferred]** When an order becomes `DELIVERED`, the meal becomes `DELIVERED` in the same transaction.

---

## 6. Detailed Use Cases

### UC-1: Add Surplus Meal — AI Ingestion (Table 4.4 + Fig 4.2)

- **Actor:** Restaurant. **Precondition:** registered, verified, signed in.
- **Flow (from the sequence diagram):**
  1. User taps **"Add Meal with AI Scan"**.
  2. App opens the camera → image as Base64.
  3. `POST /api/v1/meals/scan` (Base64 image + location).
  4. Backend validates request and token.
  5. Backend forwards the image to the AI vision service.
  6. Service returns JSON `{category, quantity, confidence}`.
  7. `200 OK` → app auto-populates category and weight.
  8. User reviews, edits **expiry time**, confirms.
  9. `POST /api/v1/meals/commit` (verified form data).
  10. `INSERT INTO Meals (Title, AI_Category, Quantity_KG, Expiry_Time, Status)`.
  11. `201 Created` → popup **"Meal Listed Successfully"**.
- **Alternative:** low AI confidence → manual entry.
- **Postcondition:** meal visible to nearby charities with status `AVAILABLE`.

### UC-2: Reserve Meal (Table 4.5)

- **Actor:** Charity. **Precondition:** verified, signed in, at least one meal available nearby.
- **Flow:**
  1. Browse available meals on the map, ranked by distance.
  2. Select a meal and confirm reservation.
  3. Atomic database update locks the listing.
  4. Restaurant is notified; optimized delivery route is generated.
- **Alternative:** another charity reserved first → "meal is no longer available".
- **Postcondition:** status `RESERVED`, restaurant notified, route issued to courier.

**[Inferred] Simple atomic reservation:**

```sql
UPDATE Meals SET Status='RESERVED'
WHERE Meal_ID=? AND Status='AVAILABLE' AND Expiry_Time > NOW();
-- affected_rows = 0 → "no longer available"; otherwise create the Order in the same transaction
```

### UC-3: Donate Homemade Surplus — Individual (FR-10) **[missing from Fig 4.1, must be added]**

- Same flow as UC-1, owned by an individual user instead of a restaurant, with the meal's own GPS location.

### UC-4: Discover & Request Nearby Distribution — Individual (FR-10, Fig 4.1)

- Individual sees nearby available items/distribution points and requests one ("Request certified delivery").

---

## 7. Architecture (§5.1, Fig 5.1)

```
[ Restaurant App ]  [ Charity/NGO App ]  [ Individual/Donor App ]   ← Flutter
                \           |            /
           [ API Gateway / REST  (HTTPS + JWT) ]
     /        |            |              |             \
[Notification] [Meal Listing &] [Auth & Authz  ] [Smart Matching &] [AI Ingestion]
[  Service   ] [ Lifecycle    ] [RBAC/OTP/OAuth] [ Geo-Routing    ] [ (Vision)   ]
                             |              ↘ Google Maps     ↘ Vertex AI / Vision
                 [ Cloud MySQL (3NF) ]
```

| Service                      | Responsibility                                                        |
| ---------------------------- | --------------------------------------------------------------------- |
| API Gateway                  | Single secured entry point; authenticates JWT and routes requests     |
| Auth & Authorization         | Registration, verification, OTP, OAuth 2.0, role-based access control |
| Meal Listing & Lifecycle     | Create listings, manage status transitions                            |
| Smart Matching & Geo-Routing | Rank meals by distance; compute courier routes via Maps API           |
| AI Ingestion                 | Forward images to Vision API; return category + quantity              |
| Notification                 | Real-time updates to relevant clients                                 |

> Practical note: "microservices" can be implemented as **one FastAPI app split into one router/module per service**. This preserves the separation the report describes without operational complexity.

---

## 8. Database

### 8.1 As specified in the report (Table 5.1, §5.2.1, Fig 5.2)

```sql
CREATE TABLE Users (
  User_ID        INT AUTO_INCREMENT PRIMARY KEY,
  Name           VARCHAR(120) NOT NULL,
  Email          VARCHAR(150) UNIQUE,
  Phone          VARCHAR(20)  UNIQUE,
  Password_Hash  VARCHAR(255) NOT NULL,
  User_Type      ENUM('RESTAURANT','CHARITY','INDIVIDUAL') NOT NULL
);
CREATE TABLE Restaurants (
  Rest_ID             INT AUTO_INCREMENT PRIMARY KEY,
  User_ID             INT NOT NULL,
  Commercial_Register VARCHAR(30) UNIQUE NOT NULL,
  Location_Lat        DOUBLE,
  Location_Lng        DOUBLE,
  Rating              FLOAT DEFAULT 0,
  FOREIGN KEY (User_ID) REFERENCES Users(User_ID)
);
CREATE TABLE Charities (
  Charity_ID        INT AUTO_INCREMENT PRIMARY KEY,
  User_ID           INT NOT NULL,
  License_Number    VARCHAR(30) UNIQUE NOT NULL,
  Authorized_Person VARCHAR(120),
  Coverage_Area     GEOMETRY,
  FOREIGN KEY (User_ID) REFERENCES Users(User_ID)
);
CREATE TABLE Meals (
  Meal_ID      INT AUTO_INCREMENT PRIMARY KEY,
  Rest_ID      INT NOT NULL,
  Title        VARCHAR(150),
  AI_Category  VARCHAR(80),
  Quantity_KG  FLOAT,
  Expiry_Time  TIMESTAMP,
  Status       ENUM('AVAILABLE','RESERVED','DELIVERED','EXPIRED') DEFAULT 'AVAILABLE',
  FOREIGN KEY (Rest_ID) REFERENCES Restaurants(Rest_ID)
);
CREATE TABLE Orders (
  Order_ID            INT AUTO_INCREMENT PRIMARY KEY,
  Meal_ID             INT NOT NULL,
  Charity_ID          INT NOT NULL,
  Order_Date          TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  Assigned_Driver     VARCHAR(120),
  Delivery_Route_Data JSON,
  Logistics_Status    ENUM('PENDING','EN_ROUTE','DELIVERED') DEFAULT 'PENDING',
  FOREIGN KEY (Meal_ID)    REFERENCES Meals(Meal_ID),
  FOREIGN KEY (Charity_ID) REFERENCES Charities(Charity_ID)
);
```

Relationships: Users 1:1 Restaurants, Users 1:1 Charities, Restaurants 1:N Meals, Meals 1:N Orders, Charities 1:N Orders.

### 8.2 Schema gaps that must be closed for the requirements to work **[Inferred]**

| #  | Gap                              | Why it matters                                                                       | Suggested fix                                                                                                |
| -- | -------------------------------- | ------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------ |
| 1  | `Password_Hash NOT NULL`       | OTP and Google/Apple users have no password                                          | Make nullable +`Auth_Providers(User_ID, Provider, Provider_UID)`                                           |
| 2  | No`ADMIN` in `User_Type`     | FR-12 needs an admin                                                                 | Add`'ADMIN'` to the ENUM                                                                                   |
| 3  | No verification status           | TC-1 requires "pending verification"                                                 | `Verification_Status ENUM('PENDING','APPROVED','REJECTED')` on Restaurants and Charities (or on Users)     |
| 4  | Meals tied to restaurants only   | FR-10: individuals donate homemade surplus                                           | Make`Rest_ID` nullable + add `Donor_User_ID`, or link meals to `User_ID` directly                      |
| 5  | No per-meal location             | FR-3 requires "precise GPS location" per listing; individuals have no location table | `Location_Lat`, `Location_Lng` on Meals                                                                  |
| 6  | No meal image                    | The photo is central to the idea                                                     | `Image_URL` + `AI_Confidence FLOAT` on Meals                                                             |
| 7  | No table for individual requests | FR-10: "request nearby distributions"                                                | Let Orders accept`Requester_User_ID` instead of/alongside `Charity_ID`, or a separate `Requests` table |
| 8  | No notifications table           | FR-4, FR-11                                                                          | `Notifications(ID, User_ID, Type, Message, Is_Read, Created_At)`                                           |
| 9  | No OTP storage                   | FR-9                                                                                 | `Otp_Codes(Phone, Code_Hash, Expires_At, Attempts)`                                                        |
| 10 | Driver is free text only         | Charities have "administrators and drivers"                                          | `Drivers(Driver_ID, Charity_ID, Name, Phone)` or keep as text for phase 1                                  |
| 11 | No`Created_At`                 | Analytics and ordering                                                               | `Created_At` on all tables                                                                                 |
| 12 | `Rating` has no source         | No rating screen is described                                                        | `Ratings(Order_ID, Score)` or drop the column                                                              |

---

## 9. Non-Functional Requirements (Table 4.2)

| Category           | Exact requirement                                                                                                                                         |
| ------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Security & privacy | Passwords hashed with**bcrypt**; all traffic over **HTTPS/TLS**; role-based **JWT**; invalid/expired token = authorization error (TC-5) |
| Reliability        | **99.9%** availability target, cloud auto-scaling; listings must not be lost to outages                                                             |
| Performance        | Core DB operations**≤ 2 seconds** under concurrent load, consistent state across clients (TC-6)                                                    |
| Usability          | Clean, accessible, consistent UI with minimal data entry for kitchen staff and volunteers                                                                 |
| Scalability        | Service-oriented backend; AI ingestion scalable independently                                                                                             |
| Maintainability    | Modular, documented code; clear presentation / application / data separation                                                                              |
| Cost               | **[Inferred from §3.4]** caching and request batching to control Vision and Maps API costs                                                         |

---

## 10. User-Interface Design (§5.3, Figures 5.3–5.6)

### Visual identity

- Name: **حفظ النعمة** / **Hifz Al-Na'ma**.
- Logo: green olive branch + orange heart (`docs/report_extracted/figures/`).
- Tagline: **"معاً لتقليل الهدر وإطعام المحتاج"** ("Together to reduce waste and feed the needy").
- Colours: **deep mint green** + **soft off-white**; mock-ups use olive-green buttons; restaurant card light green, charity card orange/peach, individual card dark green.
- **UI language is Arabic, RTL** (all mock-ups are Arabic).
- **Bottom navigation** for fast context switching.
- Constrained inputs: **drop-downs** and **date/time pickers** to minimize errors.

### Screens designed in the report

1. **Splash + user-type selection** — "اختر نوع المستخدم" with 3 cards: مطعم / متجر أغذية · جمعية خيرية · عميل / أفراد.
2. **Restaurant login** — shop icon, "username / corporate email", password (show/hide), "forgot password?", "sign in", "no account? create new restaurant account".
3. **Charity login** — hands-and-heart icon, "charity license number", password, "forgot password?", "sign in", "no account? submit charity membership request".
4. **Individual login** — "mobile number or email", password, "forgot password?", "sign in", "or sign in with" + **Google** and **Apple** buttons, "no account? create new individual account".

### Screens not designed but required **[Inferred]**

| Role       | Screens                                                                                                                                                                                   |
| ---------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Common     | Sign-up per role, OTP entry, password reset, notifications, profile, "account pending verification"                                                                                       |
| Restaurant | Home (my active meals),**Add Meal with AI Scan** (camera → pre-filled form: title, category drop-down, quantity kg, expiry picker, location on map), meal detail + status, history |
| Charity    | **Map + list of meals** ranked by distance with filters, meal detail + reserve button, my orders, **route screen** for courier, assign driver, update delivery status         |
| Individual | Donate homemade surplus (same scan form), nearby distributions on map, request delivery, my requests                                                                                      |
| Admin      | Verification queue (approve/reject), user management, analytics dashboard                                                                                                                 |

---

## 11. API

**Explicitly in the report (Fig 4.2):**

| Method | Endpoint                 | Purpose                                        | Response                                 |
| ------ | ------------------------ | ---------------------------------------------- | ---------------------------------------- |
| POST   | `/api/v1/meals/scan`   | Base64 image + location → category & quantity | `200 {category, quantity, confidence}` |
| POST   | `/api/v1/meals/commit` | Save the reviewed meal                         | `201 Created`                          |

**[Inferred] The rest needed to cover FR-1..FR-12:**

```
POST  /api/v1/auth/register/restaurant      FR-1
POST  /api/v1/auth/register/charity         (membership request)
POST  /api/v1/auth/register/individual
POST  /api/v1/auth/login                     (email / CR / license / phone + password)
POST  /api/v1/auth/otp/request | /otp/verify FR-9
POST  /api/v1/auth/oauth/{google|apple}      FR-9
POST  /api/v1/auth/password/forgot | /reset
POST  /api/v1/auth/verify-email | /verify-email/resend   FR-1 (restaurant confirms its corporate email)
GET   /api/v1/meals/nearby?lat&lng&radius&category&min_qty   FR-6
GET   /api/v1/meals/mine
GET   /api/v1/meals/{id}
POST  /api/v1/meals/{id}/reserve             FR-7 (atomic, 409 if taken)
DELETE /api/v1/meals/{id}                    (donor withdraws a meal while it is still AVAILABLE)
GET   /api/v1/orders/{id}/route              FR-8
PATCH /api/v1/orders/{id}  (driver, logistics_status)
DELETE /api/v1/orders/{id}  (cancel while PENDING, meal becomes AVAILABLE again)
GET   /api/v1/notifications                  FR-11
GET   /api/v1/admin/verifications | POST .../{id}/approve|reject   FR-12
GET   /api/v1/admin/users
GET   /api/v1/admin/analytics                FR-12
```

---

## 12. Acceptance Tests (Table 6.1)

| ID                       | Test                                                   | Expected result                                                 |
| ------------------------ | ------------------------------------------------------ | --------------------------------------------------------------- |
| TC-1                     | Register a restaurant with a valid CR number and email | Account created, marked**pending verification**           |
| TC-2                     | Submit a clear food photo to the AI service            | Plausible category and quantity returned and pre-filled         |
| TC-3                     | Two charities reserve the same meal simultaneously     | **Exactly one** succeeds; the other gets "unavailable"    |
| TC-4                     | Request the route for a reserved meal                  | Optimized route returned to the courier                         |
| TC-5                     | Access with invalid or expired token                   | Denied with an authorization error                              |
| TC-6                     | Core operation under concurrent load                   | Completes within**≤ 2 seconds**                          |
| TC-7**[Inferred]** | Individual donates homemade surplus                    | Listing created and visible to nearby charities as`AVAILABLE` |

Test levels (§6.3): unit (reservation locking, hashing), integration (vision, maps, DB), system, security, performance/stress.

---

## 13. Out of Scope (§1.5) — do not build

- In-app payment processing.
- Nationwide rollout (pilot in selected urban areas only).
- Physical IoT cold-chain sensors.
- Automated integration with government registries — **verification is manual** (admin).

## 14. Future Work (§7.2) — optional

- Train a food-recognition model on local Saudi cuisine.
- Richer impact dashboard: meals rescued, weight diverted, CO₂ avoided.
- Automated registry integration.
- IoT cold-chain monitoring and in-app logistics tracking.

---

## 15. Implementation Order (Table 1.1, §4.1, §6.2)

1. MySQL database + schema (3 weeks).
2. FastAPI backend: **authentication first** → listings → matching → AI → notifications (4 weeks).
3. Flutter clients with a shared component library (5 weeks).
4. Vision API + camera integration (2 weeks).
5. QA testing (2 weeks).
6. Staging deployment + pilot + defense (1 week).

---

## 16. Contradictions in the Report (to be resolved and verified against the original)

| # | Contradiction                                                                                  | Where                                       | Suggested resolution                                            |
| - | ---------------------------------------------------------------------------------------------- | ------------------------------------------- | --------------------------------------------------------------- |
| 1 | FR-9 says individuals sign in with OTP; mock-up has a**password** field                  | FR-9 vs Fig 5.6                             | Support both: phone + OTP primary, optional password            |
| 2 | FR-1 registers restaurants with CR; login uses username/email                                  | FR-1 vs Fig 5.4                             | Register with CR + email; sign in with email                    |
| 3 | Report says "three Flutter clients"; splash selects the type inside one app                    | §5.1 vs Fig 5.3                            | **One app** with three role-based interfaces              |
| 4 | `EXPIRED` status exists with no mechanism to set it                                          | DDL                                         | Scheduled job +`Expiry_Time > NOW()` filter on every query    |
| 5 | Admin dashboard required with no UI or role                                                    | FR-12 vs DDL/UI                             | Admin section in the app (or a simple web page) +`ADMIN` role |
| 6 | Individuals donate (FR-10) but the use-case diagram and DB don't support it                    | FR-10 vs Fig 4.1,`Meals.Rest_ID NOT NULL` | Add UC-3, make meal owner generic, add per-meal location        |
| 7 | Sequence diagram is captioned "Figure 3.2" but the report calls it Figure 4.2                  | Fig 4.2 image                               | Documentation only — fix numbering                             |
| 8 | Use-case legend has garbled labels ("Stereaap Layouts", "Microcase", "Corollirer", "Descoper") | Fig 4.1 image                               | Documentation only — fix the diagram                           |
