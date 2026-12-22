# ClickUp-style project management app (MVP)

Built from *ClickUp Jaisa App – End-to-End Build Guide*. The MVP scope (Phases 1–2, plus realtime and comments from Phase 3) is done.

| Layer | Stack |
|---|---|
| App | Flutter + flutter_bloc, hydrated_bloc (offline cache), http, go_router, get_it, flutter_secure_storage, socket_io_client |
| Backend | Node.js + Express 5 (JavaScript, ES modules), Prisma, PostgreSQL, Socket.IO, JWT access + rotating refresh tokens, zod validation |
| Docs | Swagger UI at `/docs`, raw spec at `/openapi.json` |

## Run locally

**1. Backend**

Quickest way, with no Postgres install needed (uses an embedded Postgres saved in `backend/.pgdata`):
```bash
cd backend && npm install && npm run dev:local
```

With a real Postgres or Supabase:
```bash
cd backend
cp .env.example .env          # set DATABASE_URL (local Postgres or Supabase)
npm install
npx prisma db push            # create tables
npm run dev                   # http://localhost:4000  (docs: /docs)
npm run seed                  # optional demo data (login: demo@clickup.test / demo-password-123)
npm run smoke                 # 29 end-to-end API checks
```
> With Supabase's pooled connection (port 6543), add `?pgbouncer=true` to `DATABASE_URL`.

**2. App**
```bash
flutter pub get
flutter run -d chrome                                   # web
flutter run                                             # device / emulator (Android uses 10.0.2.2)
flutter run --dart-define=API_URL=https://your-api.onrender.com
```

**Tests**
```bash
flutter test                                    # BLoC + widget tests
LIVE_API=http://localhost:4000 flutter test test/live   # Flutter data layer against a running backend
```

## What's in it

- **Auth**: signup/login, JWT access token (15 min) + hashed, rotating refresh token. The client refreshes on 401 automatically.
- **Workspaces**: create/switch, members (invite by email, admin/member roles), live presence (who's online).
- **Hierarchy**: Spaces → (optional) Folders → Lists → Tasks → Subtasks.
- **Tasks**: create/edit/delete, status, priority, assignee, due date, description, subtasks.
- **List view**: grouped by status, inline status/assignee/priority editing, quick add, filter (assignee/priority/hide done/name) and sort.
- **Board view**: Kanban drag & drop across columns and within a column (fractional positions).
- **Task detail**: side panel on desktop, bottom sheet on mobile, deep link `/task/:id`; comments and activity log.
- **Realtime**: Socket.IO room per workspace (`workspace:<id>`); tasks, comments and the sidebar update live.
- **Search**: Postgres full-text (prefix) search across the workspace.
- **Permissions**: server middleware checks roles on every route; the UI hides admin-only actions.
- **Offline**: sidebar and each list are cached (hydrated_bloc) and shown instantly, then refreshed.
- **Responsive**: permanent sidebar ≥ 900 px, drawer below.

## Structure
```
backend/
  prisma/schema.prisma        # User, Workspace, WorkspaceMember, Space, Folder, List, Task, CustomField, Comment, Attachment, Activity, RefreshToken
  src/routes/                 # auth, workspaces (+spaces/folders/lists/members), tasks (+comments/activity), search
  src/lib/access.js           # permissions layer
  src/realtime.js             # Socket.IO rooms + presence
lib/
  core/                       # ApiClient, TokenStorage, DI, router, theme, shared widgets
  features/<feature>/{bloc,data,presentation}
    auth/ workspace/ tasks/ task_detail/ realtime/
```

## Deploy (all free tiers)

Full step-by-step guide: **[DEPLOY.md](DEPLOY.md)**. Short version:

- **DB**: Supabase Postgres. Copy the connection string.
- **API**: Render. `render.yaml` is a ready blueprint; set `DATABASE_URL`.
- **Web**: `flutter build web --dart-define=API_URL=<render url>`, then deploy `build/web` to Firebase Hosting or GitHub Pages.
- **Android test build**: `flutter build apk --dart-define=API_URL=<render url>`, then sideload.
- **CI**: `.github/workflows/ci.yml` runs the backend smoke tests on Postgres plus Flutter analyze/test.

## Not built yet (later phases in the guide)
Calendar/Gantt views, Docs (flutter_quill), custom-field UI (table exists), file uploads to R2 (table exists; needs R2 credentials for presigned URLs), automations (BullMQ), time tracking, email notifications, and Redis-backed presence for multiple server instances.
