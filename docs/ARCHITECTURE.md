# Architecture

See `docs/diagrams/architecture.md` for the picture.

## Parts
- **apps/user_app** — Flutter for Android, iOS and web. Offline-first: screens use a local Drift
  database; a sync service exchanges changes with Supabase.
- **apps/admin_web** — Flutter web only. No local database. Every data call is an `admin-*`
  Edge Function.
- **apps/landing** — static HTML and CSS.
- **packages/expense_core** — pure-Dart money logic shared by both apps and the tests.
- **packages/app_ui** — theme, design tokens and shared widgets.
- **supabase** — Postgres with RLS, Auth, Realtime, Storage, Edge Functions (TypeScript on Deno),
  pg_cron for scheduled jobs.

## user_app layers
```
presentation  widgets + Riverpod notifiers      (features/*/presentation)
domain        expense_core + feature use cases  (features/*/domain)
data          repositories -> Drift database    (features/*/data, core/db)
sync          outbox + push + pull + signal     (core/sync)  -> Supabase
sign-in       Supabase Auth                     (features/auth/data, core/backend)
```
- Only `core/sync` talks to Supabase, also for photos. Sign-in is the one exception: `core/backend`
  creates the client, and `features/auth/data` requests and checks the code. A test checks the imports.
- Widgets and all other repositories never call Supabase. Money maths happens only in expense_core.
- Repositories return domain types, never Drift's row classes: the code generators for Riverpod and
  freezed cannot see those.

### Folder layout (lib/)
```
core/
  config/    String.fromEnvironment values (APP_ENV, SUPABASE_URL, SUPABASE_ANON_KEY)
  backend/   creates the Supabase client
  log/       the only place that writes to the console: a fixed text and an error code
  router/    go_router and the route guard; every screen has a path
  db/        Drift database and tables; one database per user
  sync/      outbox, push, pull, live signal, sync status
  l10n/      ARB files
  platform/  services that hide mobile-only features (OCR, contacts) behind web fallbacks
features/
  auth/ friends/ groups/ expenses/ settle_up/ activity/ search/ reports/ account/
    data/ domain/ presentation/
```

## Routes and sign-in
- `/welcome`, `/welcome/email`, `/welcome/code` and `/profile-setup` lie outside the four tabs.
- The route guard sends a signed-out person to `/welcome`, and after sign-in back to the page they
  wanted. Without a name and a currency they first go to `/profile-setup` (from slice 12 on).
- The page they wanted stands in the address (`/welcome?from=/account`), so a reload keeps it. Only paths
  inside the app count; anything else leads to `/groups`.
- The guard replaces addresses in the browser's history instead of adding them. The back button never
  returns to a page that would send the person away again.
- An address that does not exist shows "page not found" to everybody, signed in or not.
- During the sign-in the email address lives only in memory: never in an address, a log or on the device.
  After a reload, `/welcome/code` therefore starts again at the email step. Once somebody is signed in, it
  is part of the saved session (encrypted on phones, in the browser's storage on the web).
- An address gets its next mail after 60 seconds. If the server refuses one, the email step also offers
  "I already have a code": the last mail may have gone out before a restart of the app.
- A damaged query (`?x=%FF`) is dropped, because go_router cannot open such a page.
- When the server ended the session, `/welcome` says so, and that the data is still on this device.
- There is no loading route. While the session and the database open, the address stays the same and the
  page shows a loading or error view.
- Invites use `/join/:inviteCode` (Phase 3).

## Sync design
The protocol, its rules and the reasons are in
[decision 0004](decisions/0004-sync-and-write-path.md). In short:

1. Every change goes to Drift first and marks its row in the `outbox` table, in one transaction.
2. When online, the app sends what waits, each thing through one database function. An expense goes
   together with its payers, splits and items. Then it pulls what changed.
3. Each group has a number, `rev`, that rises with every change. It is the only cursor.
4. The last change that reaches the server wins, for the whole expense. A deleted expense stays deleted.
   Payments are only ever added; a wrong one is undone by a new one.
5. While a group is open, a private signal says "group changed", without any content. The app then
   pulls as usual.
6. Friend requests, removing a member, leaving or deleting a group, and changing the currency of a synced
   group need a connection.
7. The UI shows the sync status (synced, n changes waiting, offline, error with "Try again"). A change
   that the server rejects stays visible, marked "Not saved for the others".

Each user has their own local database. Signing out empties it, after a question if changes still wait.
An expired session deletes nothing.

## Web specifics
- **Offline:** an open tab keeps working without a connection and syncs later. Opening or reloading the
  web app needs a connection, because Flutter no longer caches the app itself. Our own service worker
  changes that in Phase 3.
- Drift on web uses its WebAssembly build. `sqlite3.wasm` and the Drift worker lie in `web/` and must fit
  the locked package versions; `check.sh` compares them (from Phase 1, slice 10).
  Follow Drift's current web setup guide.
- Path URL strategy (no `#` in URLs); the static host must serve `index.html` for unknown paths.
- Responsive shell: NavigationBar under 600 px, NavigationRail from 600 px, 264 px side panel from
  1200 px (`docs/DESIGN.md` section 5).
- PWA manifest and icons so users can install the web app.
- Push on web uses Firebase Cloud Messaging web push (needs a service worker).
- Mobile-only: ML Kit OCR and the contacts picker. Web falls back to manual receipt items and
  invite links.

## admin_web
- Signs in with Supabase Auth and requires MFA (TOTP).
- On start, calls `admin-me` to learn its role; hides modules and guards routes by role.
- Every action calls an `admin-*` Edge Function, which re-checks the role on the server, reads
  only `admin_v_*` aggregate views or account metadata, writes `admin_audit_log`, then returns.

## Environments and config
| Environment | Backend | App config |
| --- | --- | --- |
| Local | `supabase start` (Docker) | `config/dev.json` via `--dart-define-from-file` |
| CI | `supabase db start` for the database tests, `supabase start` for the backend tests | placeholder defines; the backend tests use the keys of their own Supabase |
| Production | Supabase cloud project | GitHub secrets at build time |

Add a staging project later if you need one; the workflows only need new secrets.

## Hosting
- User web app, admin web app and landing page: three static sites (Cloudflare Pages in
  `deploy.yml`; any static host works).
- Mobile: Google Play and the App Store.
- Push: Firebase Cloud Messaging. Currency rates: one daily fetch by a scheduled Edge Function.

## Keeping costs near zero
Offline-first reads, delta sync, on-device OCR and charts, one shared FX fetch, compressed and
capped photos, static hosting.
