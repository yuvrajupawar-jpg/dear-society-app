# Dear Society — Development Matrix

Single source of truth for **where things live**, so changes land in the exact file without re-reading the whole codebase. Update this whenever a file/endpoint/model is added.

Live backend: **https://dear-society-api.onrender.com** (prefix `/api`) · Repo: `dear-society-app` (branch `main`)

---

## 1. "I need to change X" → go here

| Want to change… | File |
|---|---|
| A member/OTP or team/password login rule | `backend/src/auth/auth.service.ts` |
| Add/rename an API auth endpoint | `backend/src/auth/auth.controller.ts` + `auth/dto.ts` |
| Database shape (tables/columns/enums) | `backend/prisma/schema.prisma` → then `prisma db push` |
| Initial/demo data & team admin login | `backend/prisma/seed.ts` |
| Email / SMS / WhatsApp sending | `backend/src/notifications/notifications.service.ts` |
| Roster import parsing | `backend/src/roster/roster.service.ts` |
| Case classify / approve / Y-forms | `backend/src/cases/cases.service.ts` |
| Shares, certificate, registers PDFs | `backend/src/records/records.service.ts` |
| Owner intake, OCR, application, nomination | `backend/src/me/me.service.ts` |
| Reports & filters, Excel export | `backend/src/reports/reports.service.ts` |
| Banners / home content | `backend/src/content/` |
| Checklist items | `backend/src/checklist/` |
| Server port / CORS / health / static uploads | `backend/src/main.ts` |
| Container startup (schema push, seed, run) | `backend/start.sh` |
| Hosting plan / env vars / DB | `render.yaml` |
| Login UI (Member OTP vs Team password) | `mobile/lib/screens/login_screen.dart` |
| Password reset screen | `mobile/lib/screens/reset_password_screen.dart` |
| App → API calls | `mobile/lib/api/api_client.dart` |
| Brand colors / theme | `mobile/lib/theme/app_theme.dart` |
| App start / reset-link routing | `mobile/lib/main.dart` |

---

## 2. Auth model (who logs in how)

- **Members** (flat owners, role `OWNER`): phone + **OTP**. Logins created from the roster import.
- **Team** (roles `COMMITTEE` / `LEGAL` / `ADMIN`): **User ID + password**, hidden field + "Forgot password" → email reset link.
- Seeded team logins (idempotent, in `seed.ts`): `admin` (ADMIN) and `committee` (COMMITTEE). Default password = env `SEED_ADMIN_PASSWORD` or `ChangeMe@123`.

### Auth endpoints (`/api/auth/*`)
| Method + path | Body | Purpose | Service fn |
|---|---|---|---|
| POST `/auth/request-otp` | `{phone, channel?}` | member: send OTP | `requestOtp` |
| POST `/auth/verify-otp` | `{phone, code}` | member: verify → JWT | `verifyOtp` |
| POST `/auth/silent/start`·`/complete` | phone / provider body | opt-in silent (off) | `SilentAuthService` |
| POST `/auth/login-password` | `{username, password}` | team: login → JWT | `loginPassword` |
| POST `/auth/forgot-password` | `{username or email}` | team: email reset link | `forgotPassword` |
| POST `/auth/reset-password` | `{token, password}` | team: set new password | `resetPassword` |
| POST `/auth/team/create` (ADMIN) | `{username,password,name,email?,role?,phone?}` | admin adds team user | `createTeamUser` |

---

## 3. Backend module map (`backend/src/<module>/`)

Each module = `*.module.ts` (wiring) + `*.controller.ts` (routes) + `*.service.ts` (logic). Guards: `auth/jwt.guard.ts`, `auth/roles.guard.ts`, `auth/roles.decorator.ts` (`@Roles('COMMITTEE','ADMIN','LEGAL')`).

| Module | Key routes (prefix `/api`) |
|---|---|
| `auth` | see §2 |
| `me` | GET `/me` · POST `/me/declare` · `/me/documents` (PDF ≤1MB) · `/me/documents/:id/ocr` · `/me/application:generate` · `/me/nomination`(:generate) |
| `roster` | POST `/roster/import?societyId=` · GET `/roster/members?societyId=` · `/roster/imports` |
| `cases` | POST `/cases/classify` · `/cases/:id/approve` · `/cases/:id/refer` · `/cases/:id/form?type=Y4\|Y5\|Y5A` |
| `records` | POST `/membership/:id/shares:allot` · `/membership/:id/certificate:generate` · `/registers:generate?societyId=&type=` |
| `reports` | GET `/reports/catalog` · POST `/reports/query` · GET `/reports/export` |
| `content` | GET `/content/home` · `/banners` · admin `/banners`(upload/CRUD/reorder) |
| `checklist` | GET `/checklist` · config POST/PATCH/DELETE · `/checklist/:id/response` |
| `members` | GET `/members/status-summary` · list/get |
| `society` | GET/POST `/societies` |
| `audit` | GET `/audit` (global interceptor logs mutations) |
| `notifications` | no routes — gateway used by auth/cases (SMTP/MSG91/WhatsApp, logs if unconfigured) |

---

## 4. Prisma models (`backend/prisma/schema.prisma`)

Society · Unit · Person · **AppUser** (phone, username, passwordHash, role, status) · **PasswordReset** · Membership (status DRAFT/CURRENT/CEASED, type MEMBER/ASSOCIATE/JOINT/PROVISIONAL/NOMINAL) · Share · ShareCertificate · Nomination · Document (DocType enum) · Case (CaseType/CaseState) · Otp · Banner · ChecklistItem · ChecklistResponse · RosterImport · AuditLog.
Enums are **multi-line** (Prisma requires one value per line — single-line broke the first deploy).

---

## 5. Mobile map (`mobile/lib/`)

| File | Role |
|---|---|
| `main.dart` | app root; routes to ResetPasswordScreen if URL has `?token=`, else LoginScreen |
| `theme/app_theme.dart` | `Brand` colors (amber #F5A623, charcoal); `Brand.theme()` |
| `api/api_client.dart` | all HTTP calls; `baseUrl` from `--dart-define=API_BASE`; token in SharedPreferences |
| `screens/login_screen.dart` | Member(OTP) / Team(ID+password) toggle; forgot-password dialog |
| `screens/reset_password_screen.dart` | set new password from email token |
| `screens/owner_home.dart` | member: My Unit, Documents, Downloads |
| `screens/documents_screen.dart` | reason selector + rule-based upload list (PDF ≤1MB) |
| `screens/committee_home.dart` | dashboard + Members/Registers/Reports + Admin (banners, checklist) |
| `screens/members_screen.dart` | classify/approve/refer/Y-form/shares/certificate |
| `screens/registers_screen.dart`·`reports_screen.dart`·`roster_import_screen.dart` | P4/P5 committee screens |
| `screens/manage_banners_screen.dart`·`checklist_builder_screen.dart` | admin screens |

Run web: `flutter run -d chrome --dart-define=API_BASE=https://dear-society-api.onrender.com/api`
Build APK: `flutter build apk --release --dart-define=API_BASE=https://dear-society-api.onrender.com/api`

---

## 6. Infra / deploy

- **Render Blueprint** (`render.yaml`): `dear-society-api` (Docker web, Starter) + `dear-society-db` (Postgres). Auto-deploys on push to `main`.
- Startup: `backend/start.sh` = `prisma db push` → `prisma db seed` (idempotent) → `node dist/main.js`.
- Key env: `DATABASE_URL` (auto), `JWT_SECRET` (auto), `OTP_DEV_ECHO` (pilot), `SEED_ADMIN_PASSWORD`, `APP_BASE_URL` (reset-link host), notification gateway (`NOTIFY_EMAIL=smtp` + `SMTP_*`) — set in Render dashboard.
- Frontend targets: same Flutter code → Android (Play Store), iOS, Web.

---

## 7. Known follow-ups
- Real SMS/WhatsApp gateway for member OTP + email (SMTP) for reset links (currently logs when unconfigured).
- Admin screen to create/manage team users (endpoint exists: `/auth/team/create`).
- Uploads persist on the Render disk (`/app/uploads`); move to object storage for scale.
- `file_picker` bumped to ^8.1.2 for the Android build (v1-embedding fix).
