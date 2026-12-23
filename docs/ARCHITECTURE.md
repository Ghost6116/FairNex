# Architecture

See `docs/diagrams/architecture.md` for the picture.

## Parts
- **apps/user_app** — Flutter for Android, iOS and web. Offline-first: screens use a local Drift
  database; a sync service exchanges changes with Supabase.
- **apps/admin_web** — Flutter web only. No local database. Every data call is an `admin-*`
  Edge Function.
- **apps/landing** — static HTML and CSS in English and German, for now for the test version. No JavaScript, and
  nothing comes from another server: the script rules in `_headers` block both.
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
  creates the client, and `features/auth/data` requests and checks the code.
- Widgets and all other repositories never call Supabase, and widgets reach the database only through
  repositories. A test checks the imports. Money maths happens only in expense_core.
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
  sync/      outbox, push, pull, live signal, sync status, and the rules for texts that others see
  l10n/      ARB files
  platform/  services that hide mobile-only features (OCR, contacts) behind web fallbacks
features/
  auth/ friends/ groups/ expenses/ settle_up/ activity/ search/ reports/ account/
    data/ domain/ presentation/
```

## Local database
- `core/db` holds one Drift database per person, named `fairnex_<user id>`. On a phone it lies in the
  private support folder of the app; in a browser, drift picks the storage (IndexedDB in Chrome, Edge and
  Safari, private files in Firefox). One function opens it on every platform.
- `currentDatabaseProvider` gives the database of the person who uses the device, or null. When the person
  changes, the old one is closed and every query on it fails. So nothing keeps it: always `watch` the
  provider.
- Opening takes at most 15 seconds. After that, or after an error, the app shows "FairNex cannot start". The
  same happens in a browser that could keep the data only in the memory, or in which two tabs could overwrite
  each other's changes.
- Signing out deletes the database. The deletion waits up to 5 seconds until nobody uses it. In a browser
  that is a lock which all tabs share: every open tab holds it, and closes the database as soon as it hears of
  the sign-out. With a slow server that can be late, so the sign-out tries once more at its end. If a tab still
  does not let go, nothing is deleted, the mark "to be emptied" stays, and the next start tries again in the
  background. Never delete a browser database without this lock: the browser would do it later, perhaps when
  new data is in it.
- The outbox has one row for each changed thing, however often it was changed.

**Changing the tables:**
1. Change `core/db/tables.dart` and raise `schemaVersion` in `app_database.dart`.
2. In `apps/user_app`, run `dart run build_runner build` and `dart run drift_dev make-migrations`. That saves
   the new tables in `drift_schemas/` and writes `app_database.steps.dart`.
3. Run the steps in `onUpgrade`, in one transaction:
   `transaction(() => VersionedSchema.runMigrationSteps(..., steps: migrationSteps(from1To2: ...)))`. Without
   it (also with the generated `stepByStep`), an app that is stopped in the middle of a step can never start
   again. Keep the error for a higher `from` before it. Only add things: in a browser, a tab with the older app
   can still be open.
4. `test/drift/app_database/migration_test.dart` checks every old version by itself. Add a test that stops the
   upgrade of a real file halfway and opens it again, and one with data when a step changes existing rows.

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
[decision 0004](decisions/0004-sync-and-write-path.md), the exact agreement between app and database in
[SYNC_CONTRACT.md](SYNC_CONTRACT.md). In short:

1. Every change goes to Drift first and marks its row in the `outbox` table, in one transaction.
2. When online, the app sends what waits, each thing through one database function. An expense goes
   together with its payers, splits and items. Then it pulls what changed. All these functions are in the
   schema `api`, and the API shows nothing else, no table either.
3. Each group has a number, `rev`, that rises with every change. It is the only cursor.
4. The last change that reaches the server wins, for the whole expense. A deleted expense stays deleted.
   Payments are only ever added; a wrong one is undone by a new one.
5. While a group is open, a private signal says "group changed", without any content. The app then
   pulls as usual.
6. Friend requests, removing a member, leaving or deleting a group, and changing the currency of a synced
   group need a connection.
7. The UI shows the sync status (synced, n changes waiting, offline, error with "Try again"). A change
   that the server rejects stays visible, marked "Not saved for the others".

Signing out deletes the local database, after a question if changes still wait. An expired session deletes
nothing.

### In the code
Everything is in `core/sync`:

| File | Does |
| --- | --- |
| `sync_api.dart`, `supabase_sync_api.dart` | The functions of the server. The second one is the only place that calls them. Every request carries the token of the person whose database is open, and no other |
| `sync_failure.dart` | Sorts every error by what the app does next |
| `sync_engine.dart` | One run: load, send what waits, load again if something was sent |
| `sync_kind.dart`, `profile_sync.dart` | What the engine has to know about one kind of thing |
| `outbox.dart` | `noteChange`: a repository calls it in the transaction that changes the row |
| `sync_runner.dart` | Decides when to run, and keeps the status |
| `sync_providers.dart` | `syncRunnerProvider` (sync now, send everything, try again, discard) and `currentSyncStatusProvider` |

- **When it runs:** at the start and after a sign-in, after every local change, when the app comes back to the
  front, when the browser is online again, and by hand. After a failure it waits 2 seconds, then twice as long
  each time up to a minute, plus up to a quarter by chance. "Sign in again" and a disabled account end that.
- **Never twice at once:** a run that is asked for during another one follows it. The tabs of a browser take
  turns with a Web Lock. That only saves work: if two tabs do run at once, for example because one hangs with
  the lock, the operation ids, the counters and the transactions keep the data right.
- **The profile** has no `rev`. So a loaded one counts only when nothing waited or changed on the device since
  the question was sent. Its outbox row holds only the fields that the person changed: a new name on
  one device and a new currency on another one do not undo each other. One case is left: the answer to a new
  name gets lost, another device changes the name, and then the first one changes its currency. It sends both
  fields again, and its older name wins.
- **After "Discard"** without a connection the profile still shows the discarded values. `isOutdated` says so
  until the next sync, and until then everything that the person saves is sent, also if it looks the same.
- **A late request** (`stale`) that still matters goes out again at once, with a number that is a million
  higher. So a device whose data comes from an old backup catches up with one request.
- **Offline** means that the last request got no answer. No package tells the app about networks.
- **Logs** hold a fixed text and the code of the error.

**Adding a kind** (groups, members, expenses, payments):
1. Add its value to `OutboxKind`, at its place in the sending order, and its tables.
2. Write a `SyncKind` and put it into the list in `sync_runner.dart`. Something that is sent as a whole, like
   an expense, notes no fields: its `payloadOf` reads the tables. When something that it refers to has no number
   from the server yet, `payloadOf` returns null and the change waits.
3. Teach `test/support/fake_sync_server.dart` the new function, and `sync_api_contract.dart` its rules. The
   contract runs against the fake server in `test/` and against the real one in `test_backend/`.
4. Add its actions to `test/sync_convergence_test.dart`: devices with a bad network must end up equal.

## Web specifics
- **Offline:** an open tab keeps working without a connection and syncs later. Opening or reloading the
  web app needs a connection, because Flutter no longer caches the app itself. Our own service worker
  changes that in Phase 3.
- Drift on web uses its WebAssembly build. `sqlite3.wasm` and `drift_worker.js` lie in `web/` and must fit
  the locked package versions. `check.sh` runs `check_web_db_files.sh`, which compares them and says what to
  download after an update. The app loads both from its own address, never from another one.
- The app sends no COOP or COEP headers. Drift would be a little faster with them, but they break sign-in
  windows and pictures from other sites.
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
- The landing page needs values that only the owner knows. They are written as gaps, such as `[[APP_URL]]`, and
  `deploy.yml` does not publish the page while one is left.
- Mobile: Google Play and the App Store.
- Push: Firebase Cloud Messaging. Currency rates: one daily fetch by a scheduled Edge Function.

## Keeping costs near zero
Offline-first reads, delta sync, on-device OCR and charts, one shared FX fetch, compressed and
capped photos, static hosting.
