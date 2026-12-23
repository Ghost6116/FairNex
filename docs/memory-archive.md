# Memory archive

Older entries moved out of MEMORY.md by `/update-memory`, newest first. Claude does not load this
file automatically; it reads it when it needs the history.

## Decisions
- 2026-12-23 — Android's back button goes to Groups first and leaves the app from there. Why: it is
  what Android recommends and people expect.
- 2026-12-22 — Brand: always "FairNex", made for a new generation of users. Never described as a
  copy or "style" of another app.
- 2026-12-22 — App name: FairNex. Trademark and domain check still to do before launch.
- 2026-12-22 — SQL, not NoSQL: Postgres on Supabase. Why: groups, members, expenses, splits and
  settlements are relational; balances are sums; the database enforces totals and RLS; Postgres
  can move to any host later.
- 2026-12-22 — One Flutter codebase for the user app on Android, iOS and web; a second Flutter web
  app for admins; static HTML landing page. Why: one language and one copy of the money code.
- 2026-12-22 — Supabase backend (Postgres + RLS, Auth, Realtime, Storage, Edge Functions).
  Why: generous start, open source, can be self-hosted later. See docs/decisions/0001-stack.md.
- 2026-12-22 — Offline-first user app with Drift; admin app is online-only and uses Edge Functions only.
- 2026-12-22 — Monorepo with Dart pub workspaces: apps/user_app, apps/admin_web,
  packages/expense_core, packages/app_ui.
