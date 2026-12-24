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
  each other's changes. Whoever is signed in can sign out on that page: nothing else leads out of a damaged
  database. The page says before that changes which were not sent are lost.
- Opening reads one row of every table, because SQLite notices some damage only then. If a query of the whole
  app fails later, its provider reports that to `currentDatabaseReadyProvider.notifier.fail`, and the same page
  appears.
- Signing out deletes the database. The deletion waits up to 5 seconds until nobody uses it. In a browser
  that is a lock which all tabs share: every open tab holds it, and closes the database as soon as it hears of
  the sign-out. With a slow server that can be late, so the sign-out tries once more at its end. If a tab still
  does not let go, nothing is deleted and the mark "to be emptied" stays. Every open tab then tries again every 5
  seconds, so it does not matter which one is closed. The app also tries at every start, and the welcome page
  says so until the data is gone
  (`currentLeftoverProvider`). A database that never opened does not hold this up: closing it takes at most 2
  seconds. Never delete a browser database without this lock: the browser would do it later, perhaps when
  new data is in it.
- The outbox has one row for each changed thing, however often it was changed.
- A repository that shows several tables at once uses `watchTables`: one read, in one transaction, after every
  change in one of them. Everybody who listens gets the present state first, however late they start.

**Changing the tables:**
1. Change `core/db/tables.dart` and raise `schemaVersion` in `app_database.dart`.
2. In `apps/user_app`, run `dart run build_runner build` and `dart run drift_dev make-migrations`. That saves
   the new tables in `drift_schemas/` and writes `app_database.steps.dart`.
3. Run the steps in `onUpgrade`, in one transaction:
   `transaction(() => VersionedSchema.runMigrationSteps(..., steps: migrationSteps(from1To2: ...)))`. Without
   it (also with the generated `stepByStep`), an app that is stopped in the middle of a step can never start
   again. Only add things: in a browser, a tab with the older app can still be open. That tab gets an error when
   it meets the newer database, and leaves it as it is.
4. Write an index as `@TableIndex.sql('CREATE INDEX IF NOT EXISTS ...')`. Making a new database is no
   transaction. When the app is stopped in the middle, all of it runs again at the next start.
5. `test/drift/app_database/migration_test.dart` checks every old version by itself, and stops the upgrade of a
   real file after every single statement. Add a test with data when a step changes existing rows.

## Routes and sign-in
- `/welcome`, `/welcome/email`, `/welcome/code` and `/profile-setup` lie outside the four tabs.
- The route guard sends a signed-out person to `/welcome`, and after sign-in back to the page they
  wanted. Without a name and a currency they first go to `/profile-setup`, and nowhere else. The only other way
  out of that page is "Sign out". Saving the form is enough: the guard then leads on by itself.
- Until the app knows the profile, a `ProfileGate` shows a waiting page at the same address. For somebody
  whose profile is on the device that is an empty page for a frame or two. After 5 seconds the page also offers
  "Try again" and "Sign out". Every page for signed-in people outside the tabs needs a gate of its own; the tabs
  have one.
- A code signs nobody in any more once somebody has left its page, or has signed in or out meanwhile
  (`cancelSignIn`). While a person uses the device, also one who has to sign in again, the code of somebody else
  is refused: they have to sign out first. The library saves every new session at once, so the app then puts the
  old one back and ends the new one.
- Another tab of the browser can sign in another person. The router then closes everything without an address
  and goes to `/groups`, and the gate builds its pages anew. So no text of one person stays in a form of the
  next one.
- Somebody whose saved sign-in is no longer valid stays signed in with their data (`SignedIn` with `canSync:
  false`). They may open `/welcome/email` and `/welcome/code` to sign in again:
  `onTheWayTo(AppRoutes.welcomeEmail, router.state.uri)` leads there and back to the same page. The same counts
  when only the server refuses a session that still looks valid here (`lostSignInProvider`).
- The page they wanted stands in the address (`/welcome?from=/account`), so a reload keeps it. Only paths
  inside the app count, without the sign-in and `/profile-setup`; anything else leads to `/groups`.
- The guard replaces addresses in the browser's history instead of adding them. The back button never
  returns to a page that would send the person away again.
- Lists and questions (`showPicker`, `showPageOrDialog`, `showDialog`) have no address. They open on the
  navigator of the whole app. "Back" in the browser closes the uppermost one and the page stays. One limit is
  left: when the page is the first one in the history of the tab, the browser leaves the app without asking it.
- An address that does not exist shows "page not found" to everybody, signed in or not.
- During the sign-in the email address lives only in memory: never in an address, a log or on the device.
  After a reload, `/welcome/code` therefore starts again at the email step. Once somebody is signed in, it
  is part of the saved session (encrypted on phones, in the browser's storage on the web).
- An address gets its next mail after 60 seconds. If the server refuses one, the email step also offers
  "I already have a code": the last mail may have gone out before a restart of the app.
- A damaged query (`?x=%FF`) is dropped, because go_router cannot open such a page.
- When the server ended the session, `/welcome` says so, and that the data is still on this device. That stays
  until the next sign-in, in every tab and after a restart.
- There is no loading route. While the session and the database open, the address stays the same and the
  page shows a loading or error view.
- A page below a tab is a child of the route of that tab, so "back" leads to the tab, also after a reload. It
  has the whole window on phones; `HomeShell` hides the bottom bar.
- A form is such a child too, but on the navigator of the whole app (`parentNavigatorKey`) and with a
  `PageOrDialog` as its page: it covers everything on phones and is a dialog from 600 px. It lies outside of
  the tabs, so it needs a `ProfileGate` of its own. The first one is `/account/profile`. Its fields are the
  same widget as in `/profile-setup` (`ProfileForm`).
- `/account/licences` lists the packages with their licences, from Flutter's `LicenseRegistry`. It is a page of
  our own, because Flutter's looks different on wide windows and has no place for our navigation.
- Android's back button closes the page, then goes to Groups, then leaves the app.
- In a browser, `web/index.html` shows the logo on the canvas colour until the first frame.
  `web/flutter_bootstrap.js` removes it. Before Flutter starts, it also turns an address like `//groups` into
  `/groups`, because Flutter's engine cannot start at one with two slashes.
- Invites use `/join/:inviteCode` (Phase 3).

## Language and currencies
- Every device has its own language: the one of the device, or the one that the person chose there. The choice
  also goes into the profile as `locale`, but only for texts that the server sends. Another device does not
  take it over.
- The names of the currencies are one message in the ARB files, `currencyName`. They come from Unicode CLDR
  (`Intl.DisplayNames` of Node.js). A new currency in expense_core needs a name in both files; a test says so.
- The suggested currency is the one of the country in the device's language setting. The first two letters of
  a currency code are its country (`INR`, India). `core/l10n/currencies.dart` lists the exceptions. The
  package intl knows the currency of only about 25 countries.
- In the edit form, a new language counts at once and "Cancel" does not take it back. It belongs to the device,
  not to the profile, and the person has to be able to read the form.

## Sync design
The protocol, its rules and the reasons are in
[decision 0004](decisions/0004-sync-and-write-path.md), the exact agreement between app and database in
[SYNC_CONTRACT.md](SYNC_CONTRACT.md). In short:

1. Every change goes to Drift first and marks its row in the `outbox` table, in one transaction.
2. When online, the app sends what waits, each thing through one database function, and pulls what changed. An
   expense goes together with its payers, splits and items. All these functions are in the schema `api`, and the
   API shows nothing else, no table either.
3. Each group has a number, `rev`, that rises with every change. It is the only cursor.
4. The last change that reaches the server wins, for the whole expense. A deleted expense stays deleted.
   Payments are only ever added; a wrong one is undone by a new one.
5. While a group is open, a private signal says "group changed", without any content. The app then
   pulls as usual.
6. Friend requests, removing a member, leaving or deleting a group, and changing the currency of a synced
   group need a connection.
7. The UI shows the sync status (synced, n changes waiting, offline, error with "Try again"). A change
   that the server rejects stays visible, marked "Not saved for the others".

Signing out deletes the local database, after a question that names the changes which would be lost
(`showSignOutDialog`). Only "FairNex cannot start" signs out without it, because that page says itself what is
lost. An expired session deletes nothing. `signOutProvider` knows how far a sign-out is, without a widget:
`prepare` sends what waits, at most 10 seconds long, and then says how many changes would be lost, or that
they cannot be counted. `signOut` signs out this device or all of them, but only the person who was asked.
`signOutAtOnce` is for the page without a question.
If the server did not confirm that the others are signed out, the welcome page says so.

### In the code
Everything is in `core/sync`:

| File | Does |
| --- | --- |
| `sync_api.dart`, `supabase_sync_api.dart` | The functions of the server. The second one is the only place that calls them. Every request carries the token of the person whose database is open, and no other |
| `sync_failure.dart` | Sorts every error by what the app does next |
| `sync_engine.dart` | One run: ask for the overview, send what waits, load the groups with news, and again until nothing is new |
| `sync_kind.dart`, `profile_sync.dart` | What the engine has to know about one kind of thing |
| `grouped_sync.dart` | The rules that all things in a group share: numbers, cursor, waiting changes, "Discard" |
| `group_sync.dart`, `member_sync.dart` | Groups and the people in them |
| `expense_sync.dart`, `payment_sync.dart` | Expenses with their payers, splits and items, and payments with their undos |
| `friend_lists.dart` | Friends and requests: they always come complete and are replaced as a whole |
| `ids.dart` | The ids that every device works out in the same way |
| `outbox.dart` | `noteChange`: a repository calls it in the transaction that changes the row |
| `sync_runner.dart` | Decides when to run, and keeps the status |
| `online_calls.dart` | What works only with a connection: a complete sync, the call, a sync. It gives one of four results: done, no answer, not ready, refused with a key. After "done" with `isShown: false`, the last sync has failed, and the screen can still show the old state |
| `sync_providers.dart` | `syncRunnerProvider` (sync now, send everything, try again, discard) and `currentSyncStatusProvider` |
| `shown_sync_status.dart` | `shownSyncStatusProvider`: the status for the screens. A run of less than a second does not flash up. And `minutesSinceLastSyncProvider` |

- **When it runs:** at the start and after a sign-in, after every local change, when the app comes back to the
  front, when the browser is online again, and by hand. After a failure it waits 2 seconds, then twice as long
  each time up to a minute, plus up to a quarter by chance. "Sign in again" and a disabled account end that.
- **Never twice at once:** a run that is asked for during another one follows it. The tabs of a browser take
  turns with a Web Lock. That only saves work: if two tabs do run at once, for example because one hangs with
  the lock, the operation ids, the counters and the transactions keep the data right.
- **The profile** has no `rev`. So a loaded one counts only when nothing waited or changed on the device since
  the question was sent. Its outbox row holds only the fields that the person changed: a new name on
  one device and a new currency on another one do not undo each other.
- **A lost answer:** the outbox keeps the request of a profile or a group (`sentOpId`, `sentSeq`, `sentPayload`)
  until its answer is here, and repeats it as it was. What the person changes in the meantime goes out after it.
- **After "Discard"** without a connection the profile still shows the discarded values. `isOutdated` says so
  until the next sync, and until then everything that the person saves is sent, also if it looks the same.
- **A late request** (`stale`) that still matters goes out again at once, with a number that is a million
  higher. So a device whose data comes from an old backup catches up with one request. If that is late too,
  two devices use the same device id, and this one takes a new one. A call that works only online says `stale`
  and does the same for the next tap.
- **The limit of the day** stops only what it belongs to. For example, the 101st added friend does not hold back
  the expenses of other groups.
- **Waiting for each other:** a change is sent only when the server has everything that it names, for example
  the group and the people of an expense. If the group is rejected, the rest waits with it.
- **A group is complete** (`isComplete`) when its last page is loaded. Before that, and after "Discard" until the
  next load, no screen shows an amount that is added up from it.
- **A group that is gone** is removed with its waiting changes. The table `lost_changes` counts them, until the
  person has seen it.
- **A missing group** is one that the server lists and that is not here yet. The table `missing_groups` names it,
  so a total over several groups knows that it is not known yet.
- **An unreadable group**, for example one with a new type from a later version, does not keep out the other
  ones. The run counts as delayed then, and tries again. Nobody waits for it: totals leave it out and say so
  (`isPartial`). If it was loaded before, it keeps its old state.
- **Offline** means that the last request got no answer. No package tells the app about networks.
- **Logs** hold a fixed text and the code of the error.

**The data of groups, expenses, payments and friends:**
- `GroupRepository`, `ExpenseRepository`, `SettlementRepository` and `FriendRepository` read and write only the
  local database. `GroupActions` (leave, remove, delete, currency) and `FriendActions` use `OnlineCalls`.
- `group_ledgers.dart` reads what counts in a balance, and expense_core adds it up. Deleted expenses and rows in
  another currency than their group do not count.
- A missing balance has two reasons. The group is still loading (`isComplete` is false), or its amounts are
  beyond the limit of `Money`: then every screen says "Balance not available" for this group, also for members
  whose own amounts are small, and the totals say that it is left out (`isPartial`).
- A total over several groups is null until this device has synced once and every group is here. So "settled up"
  is never shown only because something is missing.
- Once somebody in an expense has left, its amounts are locked, also while a new text of it waits. After a rejected
  change they are not: this device does not know then who is in the version of the server.
- The leftover cents depend on the id of the expense, so the form takes a new id when it opens.

**Adding a kind** (groups, members, expenses, payments):
1. Add its value to `OutboxKind`, at its place in the sending order, and its tables. A table of things with a
   number uses `NumberedRows`.
2. Write a `GroupedSync` and put it into `_inGroups` in `sync_engine.dart`, after the kinds that it names.
   Something that is sent as a whole, like an expense, notes no fields: its `payloadOf` reads the tables.
   `needsOf` returns everything that the row names. The order of sending, "Discard" and a restored backup all
   follow from it.
3. Teach `test/support/fake_sync_server.dart` the new function, and `sync_api_contract.dart` its rules. The
   contract runs against the fake server in `test/` and against the real one in `test_backend/`.
4. Add its actions to `test/sync_convergence_test.dart`: devices with a bad network must end up equal.
5. Add them to `test_backend/random_groups_test.dart` too. It sends random requests to the real server and to
   the fake one, and compares the answers, the pages and the balances in SQL with those of expense_core.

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
