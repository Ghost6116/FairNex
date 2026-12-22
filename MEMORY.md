# MEMORY.md — project memory

Loaded at the start of every Claude Code session (CLAUDE.md imports it). Claude updates it with
`/update-memory` at the end of each session; you can edit it too. Keep it under about 120 lines:
move old "Done" and "Decisions" entries to `docs/memory-archive.md`.

This file is committed and shared. It is not the same as Claude Code's private auto memory, which
lives in your home folder.

## Status
- Current phase: 0 — Setup (not started)
- Last session: —
- Next step: answer the open questions below, then run `/start-phase 0`
- Blockers: none

## Decisions (newest first)
- 2026-12-22 — Ads: FairNex launches ad-free and the owner aims to keep it that way, but the
  public text does not promise "no ads", to keep the option of funding new features. Any future
  ads: non-personalised, never fed expense data, listed in the privacy policy first.
- 2026-12-22 — Repo: github.com/Ghost6116/FairNex, public, AGPL-3.0, SHA-1 object format.
  Before accepting outside contributions, add a contributor agreement that allows App Store
  distribution.
- 2026-12-22 — Brand: always "FairNex", made for a new generation of users. Never described as a
  copy or "style" of another app.
- 2026-12-22 — App name: FairNex. Trademark and domain check still to do before launch.
- 2026-12-22 — Start entirely on free plans: Supabase Free (database, auth, storage, functions),
  Cloudflare Pages Free (three web front ends, pages.dev addresses until a domain is bought),
  Firebase Cloud Messaging and Crashlytics (no-cost), GitHub Actions (public repo).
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

## Done
- Starter repo: docs, diagrams, Claude Code config (CLAUDE.md files, skills, agents, hooks),
  CI and deploy workflows, folder structure. Pushed to GitHub.

## In progress
- (nothing yet)

## Known issues and gotchas
- Supabase Free pauses a project after 7 days with no activity, and has no automatic backups.
  Add a scheduled backup before real users arrive (phase 4).
- Supabase Free storage is 1 GB: keep receipt photos optional and compressed to about 200 KB.
- The deploy workflow skips the web deploys until the CLOUDFLARE_API_TOKEN secret exists, and
  skips the database deploy until SUPABASE_PROJECT_REF exists.
- On Windows: run .sh scripts from Git Bash; the hooks need jq on PATH.

## Open questions for the owner
- [x] App name: FairNex
- [ ] Logo and brand colours
- [ ] Organisation id for app ids, for example `com.yourname.fairnex`
- [ ] Domain for the landing page, plus `app.` and `admin.` subdomains
- [ ] First two languages after English
- [x] Open-source license: AGPL-3.0
