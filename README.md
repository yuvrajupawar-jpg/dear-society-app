# Dear Society — Membership App (starter scaffold)

Independent mobile app for co-operative housing society membership records.
**Stack:** Flutter (mobile) · NestJS + Prisma (API) · PostgreSQL.
This is the **Phase 0 (Foundations)** scaffold from the Project Matrix roadmap: data model for all 15 tables, OTP auth, brand theme, and a login → home flow wired end-to-end.

```
dear-society/
├── backend/            NestJS + Prisma API
│   ├── prisma/schema.prisma   ← all 15 tables (matches matrix "Database" sheet)
│   ├── prisma/seed.ts         ← demo society + owner/committee logins
│   └── src/
│       ├── auth/              ← OTP request/verify + JWT
│       ├── members/           ← status-summary, list, get
│       └── prisma/            ← Prisma service/module
└── mobile/             Flutter app
    └── lib/
        ├── theme/app_theme.dart   ← brand (amber + charcoal)
        ├── api/api_client.dart    ← talks to the API
        └── screens/               ← login, owner_home, committee_home
```

## 0. Run with Docker (easiest)
```bash
docker compose up --build      # starts Postgres + API, pushes schema, seeds data
# API → http://localhost:3000/api   ·   logins: owner 9876543210 / committee 9999999999
```
Then run the Flutter app (below). No local Node/Postgres needed.

## 1. Run the backend
```bash
cd backend
cp .env.example .env          # set DATABASE_URL to your Postgres
npm install
npm run prisma:generate
npm run prisma:migrate        # creates all tables
npm run db:seed               # demo data + logins
npm run start:dev             # http://localhost:3000/api
```
Seed logins (dev): **Owner** `9876543210`, **Committee** `9999999999`.
`OTP_DEV_ECHO=true` returns the OTP in the API response so you can log in without an SMS gateway.

Try it:
```bash
curl -X POST localhost:3000/api/auth/request-otp -H 'Content-Type: application/json' -d '{"phone":"9876543210"}'
# -> {"sent":true,"channel":"WHATSAPP","devCode":"123456"}
curl -X POST localhost:3000/api/auth/verify-otp -H 'Content-Type: application/json' -d '{"phone":"9876543210","code":"123456"}'
# -> {"token":"...","role":"OWNER"}
```

## 2. Run the mobile app
```bash
cd mobile
flutter create .              # ONE-TIME: generates android/ ios/ web/ platform folders
                              # (the scaffold ships lib/ + pubspec only; this adds the host projects)
flutter pub get
flutter analyze               # static check — should report no errors
flutter run                   # Android emulator reaches the API at 10.0.2.2:3000
# iOS sim / web: pass --dart-define=API_BASE=http://localhost:3000/api
```
Log in with `9876543210` (owner) or `9999999999` (committee), enter the dev OTP shown on screen.

> **`sms_autofill` (one-tap OTP)** needs Android `minSdkVersion 19+` and the SMS Retriever
> app-hash. After `flutter create .`, set `minSdkVersion` in `android/app/build.gradle` if your
> template defaults lower. On iOS there is no SIM-hint API, so the number is typed once — the
> app already falls back to manual entry everywhere.

## P1 — Roster import & members (included)
New endpoints:
- `GET  /api/societies` · `POST /api/societies {name}` — pick/create a society
- `POST /api/roster/import?societyId=...` (multipart `file`) — upload the fixed-format roster (xlsx/csv); creates a Unit + owner Person + owner login per row
- `GET  /api/roster/imports?societyId=...` — import history
- `GET  /api/roster/members?societyId=...` — member-vs-non-member view (one row per flat)

Flow in the app: log in as **committee** (`9999999999`) → Dashboard shows live counts → tap **Import roster** (↑ icon) → pick the `1_Society_Roster_Template.xlsx` → it creates flats + owner logins → **Members** tab lists every flat as Member / Non-member. Each owner can then log in with their mobile + OTP.

> The parser tolerates the template's title/instruction rows: it finds the header row, maps columns by name (Wing, Flat No., Surname, First, Middle, Mobile, Email) and skips the REQUIRED/label row.

## P2 — Owner intake & application (included)
Owner endpoints (JWT-protected, `Authorization: Bearer <token>`):
- `GET  /api/me` — owner context: person, flat, **identity-match** (SAME / DIFFERENT), membership status
- `POST /api/me/documents` (multipart `file` + `docType`) — upload Index-II / agreement / ID / death cert
- `POST /api/me/documents/:id/ocr` — **real OCR (tesseract.js)** on the uploaded Index-II → extracts document ref, date, consideration, area (owner confirms)
- `POST /api/me/application:generate` — builds the **membership application PDF** (Rule 106C-4: ≥5 shares, ₹500 fee, agreement) → `/uploads/...`

In the app (log in as owner `9876543210`): **My Unit** shows the identity-match result and flat details · **Documents** uploads the required papers · **Downloads → Generate application** produces the print-ready PDF (opens via the device browser).

> OCR is wired with **tesseract.js** (eng+mar). PDFs are rendered to image via poppler `pdftoppm`, then read; the app auto-runs OCR right after an Index-II upload and shows what it read. First run downloads the language data (needs internet); set `OCR_ENABLED=false` to skip.

## P3 — Case resolution & approval (included)
Committee endpoints:
- `POST /api/cases/classify {unitId}` — classify a flat → **PRE_REGISTRATION / TRANSFER / RELEASE / DEATH** and create a DRAFT membership + Case
- `POST /api/cases/:id/approve` — approve → membership becomes **CURRENT** with an auto member-number; death → **PROVISIONAL** (not on certificate, Rule 106C-6)
- `POST /api/cases/:id/refer {note}` — flag for the **advocate** (e.g. unclear heirship)
- `POST /api/cases/:id/form?type=Y4|Y5|Y5A` — generate the case form: **Y-4** provisional, **Y-5** family arrangement, **Y-5A** associate

Classification rule (mirrors the Case-Handling diagram): same signatory → PRE_REGISTRATION · different + death certificate → DEATH · different + release deed → RELEASE · otherwise → TRANSFER.

In the app: **Members** tab → tap a flat → **Non-member: Classify**; **Pending: Approve / Refer to advocate / Generate Y-form**. The dashboard's Members/Pending counts update live.

## P4 — Shares, certificate, registers & nomination (included)
- `POST /api/membership/:id/shares:allot` — allot distinctive share numbers (continues the society's series; ≥5)
- `POST /api/membership/:id/certificate:generate` — **share certificate PDF** (Bye-law 9/10); blocks provisional members (Rule 106C-6)
- `POST /api/registers:generate?societyId=&type=all|formI|formJ|nomination` — **Form I / Form J / Nomination** register PDFs (landscape, print-ready)
- `POST /api/me/nomination {nomineeName,relationship,proportion}` and `POST /api/me/nomination:generate` — owner adds a nominee → **nomination form PDF** (Bye-law 32)

In the app: **Committee → Members → tap a member**: Allot shares · Generate share certificate. **Committee → Registers**: Generate all → open each PDF. **Owner → Downloads**: add nominee → Generate nomination form.

## P5 — Reports, export, audit & notifications (included)
- `GET  /api/reports/catalog` — named report presets
- `POST /api/reports/query {societyId, ...filters}` — filter on status, member type, case type, wing, certificate, nomination, docs-pending, activation, free-text; returns summary + rows
- `GET  /api/reports/export?societyId=&<filters>` — **real .xlsx export** (SheetJS)
- `GET  /api/audit` — audit trail (every mutating request is logged automatically via a global interceptor)
- **Notification gateway** (pluggable): OTP, roster invite, and approval go out via WhatsApp Cloud API / MSG91 SMS / SMTP email — selected by env (`NOTIFY_WHATSAPP`, `NOTIFY_SMS`, `NOTIFY_EMAIL`). Unconfigured = logs (dev keeps working).

In the app: **Committee → Reports** — tap filter chips (Members / Pending / Docs pending / No nomination / Not activated …), see the live count and rows, and **Export Excel**.

**Build status: P0–P5 complete + OCR (tesseract.js) + notification gateway (WhatsApp/SMS/email).** Feature-complete; production tasks are credentials, approved message templates, and hosting.

## Login — one-tap OTP (default); silent is opt-in & off
The shipped system is the **original one-tap OTP**: Phone Number Hint prefills the SIM number and the SMS Retriever auto-reads the code (manual entry as fallback; the only path on iOS).

Silent, OTP-less verification (Truecaller / carrier SNA) is **disabled by default** because those providers are **paid**. The scaffold stays in the code (`SILENT_AUTH_PROVIDER` on the API, `--dart-define=SILENT_LOGIN=true` on the app) so it can be switched on *only if a freely-available provider is used* — otherwise the original OTP system is used as-is.

## Security (hardened this pass)
- **JWT + OTP** login; rate-limited auth (5 OTP requests/min, 8 verifies/min per IP) via `@nestjs/throttler` + a global 120 req/min cap.
- **RolesGuard on every committee/legal/admin endpoint** — roster, cases, records (shares/cert/registers), reports, members, societies, banners-admin, checklist-config now require a `COMMITTEE`/`ADMIN`/`LEGAL` JWT. Owner endpoints (`/me/*`) are JWT-guarded; auth + public `content/home`/`banners` stay open.
- **Helmet** security headers; **CORS** restrictable via `CORS_ORIGINS`.
- **Uploads**: members PDF-only, ≤1 MB. **Audit log** records every mutating request.
- Remaining for production: TLS/HTTPS at the proxy, a secrets manager for keys, and a security review/pen-test.

## Admin screens (in-app)
Both live under **Committee → Dashboard → Admin**:
- **Manage banners** — upload a home-carousel photo (jpg/png/webp, ≤3 MB) via `POST /api/banners/upload`, add an optional caption + tap link, drag to reorder (`POST /api/banners/reorder`), toggle active, or remove. The public home carousel (`GET /api/banners`) reflects the active banners in this order.
- **Checklist builder** — create/edit/delete the document checklist members are asked to complete: label, answer type (Document / Date / Text), required flag, help text, and an **Applies to** case (ALL / ORIGINAL / TRANSFER / GIFT / RELEASE / DEATH / ASSOCIATE) so the right items surface per case. Endpoints: `GET/POST /api/checklist`, `PATCH/DELETE /api/checklist/:id`.

## Extras (this build)
- **Content & banners:** `GET /api/content/home` (public: services, socials, stats, banners) · `GET /api/banners` · admin (COMMITTEE/ADMIN): `POST /api/banners/upload` (image, ≤3 MB), `POST/PATCH/DELETE /api/banners`, `POST /api/banners/reorder`.
- **Checklist:** `GET /api/checklist` · config (LEGAL/ADMIN/COMMITTEE): `POST/PATCH/DELETE /api/checklist` · `POST /api/checklist/:id/response` · `GET /api/checklist/responses?membershipId=`.
- **Role security:** `RolesGuard` + `@Roles(...)` protect admin/committee/legal endpoints (used with the JWT guard).
- **Upload limit:** members may upload **PDF only, max 1 MB** (`POST /api/me/documents`) — enforced on both the API and the app.
- **Required documents (rule-based):** the member upload list is grounded in **Rule 106C-4/5/6** and the bye-laws — common docs for every applicant (registered agreement, Index-II, PAN, Aadhaar, photo, ₹500 fee) plus case-specific docs (transfer → transferor's share cert + NOC; death → death cert + share cert + indemnity + family arrangement; associate → member's recommendation). Seeded into the configurable checklist. The owner first self-declares how they acquired the flat (POST /api/me/declare) and the app then shows the exact document set for that case; the committee confirms the case at classification.

## What's next (roadmap — see Project Matrix "Roadmap" sheet)
- **P1** Roster import (xlsx/csv) → converter, invites, committee dashboard/members list
- **P2** Owner home, my unit, document upload + OCR, membership application (Rule 106C-4), checklist
- **P3** Case classifier + Y-forms (Y-4/Y-5/Y-5A), approval
- **P4** Share allotment, certificate (Bye-law 9/10), all registers, nomination
- **P5** Reports (max filters) + export, audit, notifications

> Integration TODOs are marked in code (`// TODO:`), e.g. the SMS/WhatsApp gateway in `auth.service.ts`.
