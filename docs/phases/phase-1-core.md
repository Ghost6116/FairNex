# Phase 1 — Core money loop (weeks 2–6)

Goal: people can sign in, form groups, add expenses with every split type, see balances and
settle up, on a phone and in a browser, online or offline.

## Read first
- [MONEY_LOGIC.md](../MONEY_LOGIC.md), [DATA_MODEL.md](../DATA_MODEL.md),
  [SECURITY_AND_PRIVACY.md](../SECURITY_AND_PRIVACY.md)
- [SYNC_CONTRACT.md](../SYNC_CONTRACT.md): the exact agreement between app and database
- [Decision 0004](../decisions/0004-sync-and-write-path.md) (sync and writes) and
  [decision 0005](../decisions/0005-phase-1-packages.md) (packages, sign-in, encryption)
- [user_diagram.md](../diagrams/user_diagram.md), `packages/expense_core/CLAUDE.md`,
  `apps/user_app/CLAUDE.md`

## How the work is cut
Six branches, one pull request each, 33 slices. A feature goes through all layers (database, sync,
screen) before the next one starts, the profile first. So mistakes in the sync show up early.

- Every slice ends with `bash scripts/check.sh`, a review and a commit.
- money-reviewer after slices 1 to 3, 20, 21, 22, 23, 25 and 27. security-reviewer after slices 5, 6, 14,
  18, 23, 24, 26, 28 and 29.
- No screen is built without its picture from Figma. The frames are in brackets, see
  [DESIGN.md](../DESIGN.md) section 7.

### `Task/phase-1-money`
- [ ] **1** Currencies (155 ISO codes), typing and showing amounts in English and German, a limit per
      entry.
- [ ] **2** The six split methods, several payers, one rounding function. Phone and browser code give the
      same result.
- [ ] **3** Balances, debts between people, simplified debts.

### `Task/phase-1-sign-in`
- [x] **4** Rules before tables: decisions, docs, rule files, CI on a fixed Ubuntu version, CI search for
      Google's script in the web builds.
- [x] **5** Database locked by default: no rights for anyone until a migration grants them, the schema
      `private`, test helpers, checks over every table, view and function, search for secret keys.
- [x] **6** Profiles, the write path with a daily limit, the code mail in both languages, strict sign-in
      settings, sign-in by password closed on the server.
- [x] **7** Base of the app: testable start, `android.permission.INTERNET` for release builds, https check,
      no Android backup, one log function, fixed Chrome ports, CI job "Android debug build".
- [x] **8** Sign-in data layer: encrypted session on phones, link filter, tested with the real code mail
      of the local Supabase, CI job "Backend tests".
- [ ] **9** Icon font, logo widget, then the welcome, email and code screens with the route guard
      (Foundations, M01, W01).
- [ ] **10** The Drift database on Android, in Chrome and in tests, one per user, with checked web files.
- [ ] **11** The sync engine with the profile as its first row, a fake server and a faulty network.
- [ ] **12** Profile setup, Account, sync status, sign-out (M02, W02, M14, W13).

### `Task/phase-1-groups`
- [ ] **13** Nested routes, a sign for the open tab besides colour, fixes from W03 and A01. Every tab page has
      something the Tab key can reach, also when it is empty or loading, with a test.
- [x] **14** Groups and members in the database, with the list of currencies the server accepts, also for
      `profiles.default_currency`.
- [ ] **15** Groups and members on the device, first convergence test: simulated devices with lost, late
      and repeated messages must end equal.
- [ ] **16** Groups list, create a group (M05, W05).
- [ ] **17** Group page, members, placeholder members, edit (M04, W04).

### `Task/phase-1-expenses`
- [x] **18** Expenses with payers, splits, items and the sum check in the database.
- [ ] **19** Expenses on the device: parallel writers, lost and late answers.
- [ ] **20** Add an expense with an equal split, list, detail (M08, W07, M09, W08). A group whose balance is beyond the
      limit of `Money` says "Balance not available", and all other groups still show theirs (SYNC_CONTRACT.md,
      section 6).
- [ ] **21** Exact, percent, shares, adjustment, several payers, live "amount left".
- [ ] **22** Split by items, edit, delete.
- [x] **23** Payments that can only be added, undo, rules for leaving and removing.
- [x] **24** Tables for comments and activity, no screens.
- [ ] **25** Payments and membership on the device, also in the convergence test: double undo, leave and
      rejoin, remove and add again. Then who owes whom, settle up, undo, leave (M10, W09).

### `Task/phase-1-friends`
- [x] **26** Friend requests by exact email address, the hidden group for two. Only accepted friends can be
      added to a group as real members.
- [ ] **27** Friends list and page, requests, add friends to a group, expenses without a group (also in
      the convergence test) (M06, M07, W06).
- [ ] **28** Live updates for the open group (the migration is done), list of rejected changes, storage warning
      in browsers.

### `Task/phase-1-finish`
- [ ] **29** Profile photo without location data. Upload and download go through `core/sync`.
- [ ] **30** Google and Apple buttons, hidden until the accounts exist.
- [ ] **31** End-to-end test on the Android emulator.
- [ ] **32** End-to-end test in Chrome, with a CI job. `flutter test integration_test` refuses browsers;
      Chrome needs `flutter drive` with chromedriver.
- [ ] **33** The gate below, both reviewer agents over the whole phase.

## Gate
- Two people with two accounts in a normal group edit offline on two devices (or a phone and a browser),
  sync, and agree on every balance.
- In the browser, offline means a tab that stays open. Opening or reloading it offline comes in Phase 3.
- Signing in by email is enough. Google and Apple may stay hidden.
- expense_core at 100% coverage; all RLS tests pass; both reviewer agents report no open issues.
- The iPhone app is only prepared: it cannot be built or tested on Windows.

## Not in this phase
Screens for comments and activity, push, currencies other than the group currency, invite links, search,
reports, receipts, categories, notes, the dark-mode switch, linking a placeholder member to an account,
the new landing page.
