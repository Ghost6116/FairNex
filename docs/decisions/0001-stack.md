# 0001 — Stack: Flutter everywhere, Supabase backend

Date: 2026-12-22 · Status: accepted · Versions and tools: see 0002 · Design system: see 0003
Sync: see 0004 · Phase 1 packages, sign-in and encryption: see [0005](0005-phase-1-packages.md)

## Context
One developer, working with Claude Code, is building FairNex: a free bill-splitting app on
Android, iOS and the web, plus an admin web app, with server costs near zero.

## Decision
- Flutter for the user app (Android, iOS, web from one codebase) and for the admin web app.
- Pure-Dart `expense_core` package for all money logic, shared by both apps.
- Static HTML landing page for search engines.
- Supabase: Postgres with Row Level Security, Auth, Realtime, Storage, Edge Functions, pg_cron.
- Drift for the offline database (WebAssembly on web), Riverpod, go_router, freezed.
- Dart pub workspaces for the monorepo.

## Alternatives considered
- **React or Next.js for the web apps**: better search indexing and lighter first load, but a
  second language and a second copy of the money code that could disagree with the phones.
  The landing page covers search instead.
- **Firebase Firestore**: easy start, but balances are relational sums and Firestore charges per
  document read, which grows with every balance screen.
- **PocketBase**: cheap and simple to self-host, but weaker row-level security and smaller
  ecosystem. Kept as a fallback if hosting costs force a move.

## Consequences
- Flutter web first load is heavier; acceptable because both web apps sit behind sign-in.
- Supabase free-tier limits apply; the admin cost monitor warns before they are reached, and the
  backend can be self-hosted later.
- Mobile-only plugins (ML Kit, contacts) need web fallbacks.
