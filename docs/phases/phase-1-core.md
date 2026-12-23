# Phase 1 — Core money loop (weeks 2–6)

Goal: people can sign in, form groups, add expenses with every split type, see balances and
settle up, on a phone and in a browser, online or offline.

## Read first
- docs/MONEY_LOGIC.md, docs/DATA_MODEL.md, docs/SECURITY_AND_PRIVACY.md
- docs/diagrams/user_diagram.md, packages/expense_core/CLAUDE.md, apps/user_app/CLAUDE.md

## Slices (in order)
- [ ] **1a Money core** (expense_core): Money and currency exponents; split methods equal, exact,
      percent, shares, adjustment, itemized; multiple payers; net balances; simplify debts.
      Property tests with a fixed seed. 100% coverage. Then the money-reviewer agent.
- [ ] **1b Database** (`/new-migration` for each): profiles, friendships, groups (including the
      hidden `direct` type), group_members, expenses, expense_payers, expense_splits,
      expense_items, expense_item_members, settlements, comments, activity_log; constraints,
      sum-check trigger, `updated_at` triggers, RLS, pgTAP tests. Then the security-reviewer agent.
      Supabase gives `anon` and `authenticated` access to every new table, view and function in
      `public`. Start the first migration by revoking those default privileges, and grant only what
      the app needs. RLS does not cover views: use `security_invoker`, and extend the check in
      `supabase/tests/init.test.sql` to views and materialized views.
- [ ] **1c Auth and profile**: email, Google and Apple sign-in; profile setup (name, photo,
      default currency); sign-out.
      Android release builds have no network access until `android.permission.INTERNET` is in
      `android/app/src/main/AndroidManifest.xml` (debug builds have it, so they hide the problem).
- [ ] **1d Local database and sync**: Drift tables mirroring the server, WebAssembly setup on web,
      repositories, outbox, push then pull by `updated_at`, Realtime for the open group,
      last-write-wins, sync status indicator.
      Android backs up app data to the user's Google account by default. Decide whether the local
      database may be part of that (`android:allowBackup`).
- [ ] **1e Screens**: friends list and add friend; groups list, create, edit, members, placeholder
      members; Add or Edit Expense with every split method, several payers and a live "amount
      left" hint; expense detail; group and friend balances; settle up.
      Every tab page needs something the Tab key can reach, also when it is empty or loading.
      Otherwise a keyboard user cannot get to the navigation. Add a test for it.
- [ ] **1f End-to-end test**: create a group offline, add 3 expenses, go online, check that
      server balances equal local balances. Also run it in Chrome.

## Gate
- Two devices (or a phone and a browser) edit offline, sync, and agree on every balance.
- expense_core at 100% coverage; all RLS tests pass; both reviewer agents report no open issues.

## Not in this phase
Comments UI, activity feed UI, push, currencies other than the group currency.
