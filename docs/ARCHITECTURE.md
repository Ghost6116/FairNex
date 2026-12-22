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
sync          outbox + pull + realtime          (core/sync)  -> Supabase
```
Rules: widgets never call Supabase; repositories never call Supabase directly; only `core/sync`
does. Money maths happens only in expense_core.

### Folder layout (lib/)
```
core/
  config/    String.fromEnvironment values (APP_ENV, SUPABASE_URL, SUPABASE_ANON_KEY)
  router/    go_router; every screen has a path; /join/:inviteCode for invites
  db/        Drift database and tables
  sync/      outbox, push, pull, realtime, sync status
  l10n/      ARB files
  platform/  services that hide mobile-only features (OCR, contacts) behind web fallbacks
features/
  auth/ friends/ groups/ expenses/ settle_up/ activity/ search/ reports/ account/
    data/ domain/ presentation/
```

## Sync design
1. Every write goes to Drift first and adds a row to the `outbox` table.
2. The sync service pushes outbox rows in order when online, then pulls rows changed since the
   last `updated_at` cursor per table.
3. Conflicts: last write wins per row, by server `updated_at`. Deletes are soft (`deleted_at`).
   Settlements are append-only, so they never conflict.
4. While a group screen is open, a Realtime subscription pulls that group's changes at once.
5. The UI shows sync status (synced, pending n changes, offline, error with retry).
6. Placeholder members who sign up later are merged on the server; the client pulls the result.

## Web specifics
- Drift on web uses its WebAssembly build (`sqlite3.wasm` and the Drift worker in `web/`).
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
| CI | `supabase db start` for tests | placeholder defines |
| Production | Supabase cloud project | GitHub secrets at build time |

Add a staging project later if you need one; the workflows only need new secrets.

## Hosting
- User web app, admin web app and landing page: three static sites (Cloudflare Pages in
  `deploy.yml`; any static host works).
- Mobile: Google Play and the App Store.
- Push: Firebase Cloud Messaging. Currency rates: one daily fetch by a scheduled Edge Function.

## Keeping costs near zero
Offline-first reads, delta sync, on-device OCR and charts, one shared FX fetch, compressed and
capped photos, static hosting. See section 13 of the plan doc.
