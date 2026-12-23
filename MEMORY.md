# MEMORY.md — project memory

Loaded at the start of every Claude Code session (CLAUDE.md imports it). Claude updates it with
`/update-memory` at the end of each session; you can edit it too. Keep it under about 120 lines:
move old "Done" and "Decisions" entries to `docs/memory-archive.md`.

This file is committed and shared. It is not the same as Claude Code's private auto memory, which
lives in your home folder.

## Status
- Current phase: 1 — Core money loop, on unmerged `Task/phase-1-*` branches. Phase 0 is merged.
- Last session: 2026-12-23
- Next step: finish and merge phase 1, then deploy it to the hosted test project. Owner now: part A of
  docs/HOSTED_TEST_SETUP.md (protect `main`, limit `web`, no bypass in `production`)
- Blockers: none. Before the first tester: the checklist at the end of docs/HOSTED_TEST_SETUP.md

## Decisions (newest first)
- 2026-12-23 — Hosted test with 25 to 50 people on a free Supabase project. All steps:
  docs/HOSTED_TEST_SETUP.md. Its database changes only through `deploy.yml`, with the owner's approval.
  Local development stays on the local Supabase.
- 2026-12-23 — New sign-ups are off on the hosted project and stay off until testing starts. Why: until
  phase 1 is deployed and its token hook is switched on, nothing there refuses a sign-in by password.
- 2026-12-23 — No Cloudflare token until phase 1 is merged. Why: with it, every merge publishes the web
  apps, and today they are empty and have no script rules.
- 2026-12-23 — The sign-in code has 8 digits, in the app and in the dashboard ("Email OTP length").
- 2026-12-23 — Android test version: "FairNex Beta", `com.fairnex.app.beta`, a flavour with its own key.
  `com.fairnex.app` stays for the store. How it is registered with Google (free with 50 devices, or Play
  Console for 25 dollars once) is decided before the first beta APK. Pay or register nothing until then.
- 2026-12-23 — Backup: automatic and encrypted, built after phase 1; the owner decides about its plan first.
  Its login only reads, but sees all rows, also the sign-in accounts. No tester before a full restore
  has worked.
- 2026-12-23 — Branch names: `Task/<short-name>` for every branch.
- 2026-12-23 — Tab pages have a large title on the left (`TabAppBar`), as in Figma M03. Tab icons are
  the closest Material ones; the open tab uses the filled version. See docs/DESIGN.md, section 6.
- 2026-12-23 — Privacy promise: "Our admin tools never show them", no longer "not even the people
  running the app can read them". Why: whoever has the database password can. The one exception, a
  copy of a reported note or comment, is named wherever the promise is.
- 2026-12-23 — Deploy secrets live only in protected GitHub environments, never as repository
  secrets: Supabase in `production` (owner approves, `main` only), Cloudflare in `web`. Why: any
  branch can read repository secrets. The first deploy creates `web` without protection: limit it
  to `main` before adding a secret. No `.env` file: nothing reads one.
- 2026-12-23 — GitHub Actions that are not GitHub's own are pinned to a commit, because a tag can be
  moved to other code. Update them by hand.
- 2026-12-22 — Design: Figma file https://www.figma.com/design/RsniiHYORGOGUhVOWPEhAy (pages
  Foundations, Mobile app, Web app + Admin). Map and rules: docs/DESIGN.md. Values:
  docs/design/tokens.json. Change Figma first, then tokens.json, then app_ui. See decision 0003.
- 2026-12-22 — Look: teal #0F766E (dark mode #2DD4BF) on canvas #F6F7F4; Plus Jakarta Sans (OFL),
  bundled in app_ui; the app font is never downloaded at run time.
- 2026-12-22 — Navigation: bottom bar under 600 px, rail from 600 px, 264 px side panel from 1200 px.
  The admin side panel uses the dark colour set (phase 4).
- 2026-12-22 — Figma MCP: Starter plan, about 20 tool calls a month for the whole account. Ask the
  owner before any call; at most one read per work slice; never write to the file.
- 2026-12-22 — App id `com.fairnex.app` on Android and iOS (permanent after the first store upload).
  Names: FairNex, and FairNex Admin for the admin web app.
- 2026-12-22 — Languages: English (default) and German, both from the first screen.
- 2026-12-22 — Toolchain: `material_ui` instead of the deprecated SDK Material, exact Flutter pin,
  generated files committed, Supabase CLI 3. See decision 0002.
- 2026-12-22 — Ads: FairNex launches ad-free and the owner aims to keep it that way, but the
  public text does not promise "no ads", to keep the option of funding new features. Any future
  ads: non-personalised, never fed expense data, listed in the privacy policy first.
- 2026-12-22 — Repo: github.com/Ghost6116/FairNex, public, AGPL-3.0, SHA-1 object format.
  Before accepting outside contributions, add a contributor agreement that allows App Store
  distribution.
- 2026-12-22 — Start entirely on free plans: Supabase Free (database, auth, storage, functions),
  Cloudflare Pages Free (three web front ends, pages.dev addresses until a domain is bought),
  Firebase Cloud Messaging and Crashlytics (no-cost), GitHub Actions (public repo).

## Done
- Starter repo: docs, diagrams, Claude Code config (CLAUDE.md files, skills, agents, hooks),
  CI and deploy workflows, folder structure. Pushed to GitHub.
- Phase 0: pub workspace; `Money` in expense_core; app_ui theme, tokens and `AppScaffold`; user_app
  shell with four tabs; admin_web with a sign-in placeholder; local Supabase with the init
  migration; CI, deploy and release workflows. Each slice was reviewed by separate agents. Gate passed
  on 2026-12-23: `check.sh`, both web builds, Android debug build with NDK 28.2.13676358, CI green.

## In progress
- Comparison with Figma: M03 (phone) done on 2026-12-23. The owner has exported pictures of all frames
  since then (not in this repo). W03 and A01 are compared in phase 1.

## Known issues and gotchas
- Supabase Free pauses a project after 7 days with no activity, and has no automatic backups.
- Supabase Free storage is 1 GB: keep receipt photos optional and compressed to about 200 KB.
- The deploy workflow skips the web deploys until the CLOUDFLARE_API_TOKEN secret exists. The database
  deploy works since 2026-12-23: run 6 applied the first migration. Setup steps: top of deploy.yml.
- Every merge to `main` starts a deploy that waits for the owner. A waiting one holds up the next ones:
  approve or reject it soon.
- Every Android command needs a flavour: `--flavor store`, or `--flavor beta` for the test version.
- Never copy a folder that contains `.dart_tool`: running Flutter in the copy deletes generated
  files in the original. Use `git clone` or `git worktree`.
- Web apps ask Google for nothing with today's texts (every page checked in Chrome on 2026-12-23),
  because each app declares its own `Roboto` family and is built with `--no-web-resources-cdn`.
  Keep both. Emoji and scripts that the font lacks still load from Google: see the open question.
- `check.sh` fails when `pubspec.lock` or the translations were out of date. It has updated them:
  commit them and run it again.
- For phase 1: amounts in lists need the Body/Strong style with tabular figures.
- On Windows: run .sh scripts from Git Bash; the hooks need jq on PATH.
- Owner's Windows PC (docs/SETUP_WINDOWS.md): Flutter 3.50.4 stable (Dart 3.14.4), Android SDK 36.0.0
  with licenses accepted, Supabase CLI 3.7.0, Docker 29.9.2, jq 1.8.2, Git 2.47.1, Node.js 22.11.0,
  GitHub CLI 2.108.0. Since 2026-12-23 everything is on D:, because C: was almost full: Flutter
  `D:\dev\flutter`, pub cache `D:\dev\pub-cache`, Android SDK, Gradle cache and emulator data in
  `D:\Android`, Docker data `D:\Docker`, test files `D:\FairNex_V1\scratch`. E: is a USB stick, for
  backups only.
  `java` is not on PATH; Flutter uses Android Studio's JDK 25.
  `flutter doctor` shows ✗ for Visual Studio: expected, FairNex has no Windows desktop app.

## Open questions for the owner
- [ ] More languages after English and German? (phase 2)
- [ ] Logo (the "F" square is a placeholder)
- [ ] Landing page: limit "visible only to the people in your group" to "In the app, …"? Read literally,
      it also promises that the people running the app cannot see expenses
- [ ] Domain for the landing page, plus `app.` and `admin.` subdomains (pages.dev until then)
- [ ] Is `com.fairnex.app` free in both stores, and the name FairNex as a trademark? Check before the launch
- [ ] Emoji, Hindi, Arabic, Chinese in names: Flutter web fetches those fonts from Google. Host them
      ourselves or accept it? Decide before the first public web release
- [ ] Icon package (Material outlined or a Lucide package), decide in phase 1. The open tab needs a sign
      besides colour; today's Account icon looks the same open and closed
- [ ] Official Google and Apple sign-in buttons
- [ ] Announcements in English and German (the data model has one title and body), before phase 4
- [ ] Admin idle sign-out time (designed as 15 minutes)
- [ ] One theme control (System, Light, Dark) on mobile and web Account
