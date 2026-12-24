# CLAUDE.md — FairNex

FairNex is a free, open-source app for splitting bills, made for a new generation of users: fast,
mobile-first, works offline. Every feature is free for every user: no daily limits, no Pro tier.
FairNex launches without ads. Never add ads, a paywall or tracking SDKs unless the owner decides
to (recorded in MEMORY.md). The product is always called FairNex; never describe it as a copy or
"style" of another app, and never use another app's name, logo or text.

@MEMORY.md

## What lives where
- `apps/user_app/` — Flutter app for Android, iOS and web from one codebase. Offline-first (Drift).
- `apps/admin_web/` — Flutter web app for admins. Web only. Reaches data only through Edge Functions.
- `apps/landing/` — static HTML landing page. No framework, no tracking.
- `packages/expense_core/` — pure-Dart money logic: splits, balances, debt simplification, currency.
- `packages/app_ui/` — shared theme, design tokens and widgets for both Flutter apps.
- `supabase/` — SQL migrations, RLS policies, Edge Functions (TypeScript on Deno), pgTAP tests.
- `docs/` — brief, architecture, data model, money logic, security, roadmap, phases, diagrams.
- `docs/DESIGN.md` — Figma link, screen list, tokens and component map. Exact values: `docs/design/tokens.json`.

Each app, package and `supabase/` has its own CLAUDE.md with local rules. It loads when you work there.

## Stack
Flutter stable (Dart 3, pub workspaces) · Riverpod with code generation · go_router · Drift
(SQLite, WebAssembly build on web) · freezed + json_serializable · Supabase (Auth, Postgres + RLS,
Realtime, Storage, Edge Functions, pg_cron) · Firebase Cloud Messaging · Google ML Kit text
recognition (mobile only) · GitHub Actions · static web hosting.
Do not add another state-management, routing, database or backend library without a new record
in `docs/decisions/`.

## Commands
- First-time setup: `bash scripts/bootstrap.sh`
- Every check (format, analyze, unit tests, RLS tests): `bash scripts/check.sh`
- Code generation (inside a package): `dart run build_runner build` · translations: `flutter pub get`
- User app in Chrome: `cd apps/user_app && flutter run -d chrome --web-port=3000 --dart-define-from-file=../../config/dev.json`
- Admin app in Chrome: `cd apps/admin_web && flutter run -d chrome --web-port=3001 --dart-define-from-file=../../config/dev.json`
- Local backend: `supabase start` · reset and seed: `supabase db reset` · database tests: `supabase test db`
- New migration: `/new-migration <name>` (wraps `supabase migration new`)

## Non-negotiable rules
1. Money is integer minor units plus an ISO 4217 code (`Money` in expense_core). Never use double for money.
2. Every split adds up exactly to the total. Leftover minor units are handed out deterministically.
3. Balances are computed from expenses, splits and settlements. Never store a balance.
4. All money logic lives in `packages/expense_core` with 100% test coverage. Apps call it; they never re-implement it.
5. Offline-first: user_app screens read and write the local Drift database through repositories.
   Only `core/sync` talks to Supabase. Sign-in is the one exception: `features/auth/data` and
   `core/backend`. A test checks this. Never call Supabase from a widget.
6. Every table has Row Level Security enabled and tested. A user reaches only groups they belong to.
7. Admins never read expense rows, notes, receipts or comments (items attached to a user report
   excepted). Admin data comes from aggregate views through `admin-*` Edge Functions that re-check
   the role and write `admin_audit_log`. See `docs/SECURITY_AND_PRIVACY.md`.
8. No secret in any app, in the repo or in a log. Apps get only `SUPABASE_URL` and
   `SUPABASE_ANON_KEY` via `--dart-define-from-file`. Secret keys (`sb_secret_...`, the old
   service-role key) live only in Supabase.
9. Groups, members, expenses and payments carry `rev`. Every synced main row has `updated_at`, and
   rows that can be deleted have a nullable `deleted_at`. The payers, splits and items of an expense
   are replaced together with it. Settlements and logs are append-only: a wrong payment is undone by
   a new row.
10. Accessibility and translation from day one: strings in ARB files, semantic labels, 200% text
    scale works, colour is never the only signal (owed vs owing also differs in text).
11. No analytics or ad SDKs unless the owner decides to add them. If ads ever come, they are
    non-personalised and never receive expense data, balances or contacts. Crash reporting only
    when the user opts in.

## How to work
- Start every session from MEMORY.md (imported above). For phase work use `/start-phase <n>`.
- Plan before editing more than one file. End each plan with assumptions and open questions.
- Work in small vertical slices. After each slice run `bash scripts/check.sh` (or `/check`) and fix
  everything before moving on. Never skip or delete a test to make it pass.
- Write tests together with the code. Money code gets property-style tests.
- Never edit generated files (`*.g.dart`, `*.freezed.dart`, `app_localizations*.dart`); change the
  source and regenerate.
- After money changes, ask the `money-reviewer` agent. After SQL, RLS, Edge Function or admin
  changes, ask the `security-reviewer` agent. Fix what they report.
- Keep docs in step: update `docs/ARCHITECTURE.md`, `docs/DATA_MODEL.md`, the diagrams in
  `docs/diagrams/`, or add a decision record when you change those things.
- When a product question is unclear, pick the simplest behaviour people expect from popular
  bill-splitting apps, and record it under "Decisions" in MEMORY.md.
- End every session with `/update-memory`.

## Git
- One branch per task, named `Task/<short-name>`, for example `Task/phase-1-money`.
- Conventional commits, for example `feat(expense): add percentage split`.
- Never push to `main`, never force-push, never run `supabase db push` (deploys go through CI with
  the owner's approval).
- Never commit `.env`, `config/dev.json`, keystores or `key.properties`.

## Platform notes
- Web user app: bottom NavigationBar under 600 px, NavigationRail from 600 px, 264 px side panel from
  1200 px. Every screen has a URL (path URL strategy). Drift uses its WebAssembly build; follow
  Drift's web setup guide.
  ML Kit OCR and the contacts picker are mobile-only: put them behind a service with a web fallback.
- Admin web app: web only, no Drift, no offline mode. Route guards per role; the server re-checks.
- Android emulator against a local backend: use `http://10.0.2.2:54321` as `SUPABASE_URL`.
