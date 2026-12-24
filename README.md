# FairNex

Split bills with friends, flatmates and trip groups. Free for everyone, open source.

**Status: early development.** The project is set up, but no feature works yet. The text below
describes the goal; `docs/ROADMAP.md` shows the way there.

FairNex is made for a new generation of users: add an expense in seconds, settle up with your
favourite payment app, and use it on Android, iOS or the web, even offline. Every feature is free
for everyone: unlimited expenses, multi-currency, receipt scanning, search, charts and export.

| Part | Runs on | Folder |
| --- | --- | --- |
| User app | Android, iOS, web | `apps/user_app` |
| Admin web app | Desktop browser | `apps/admin_web` |
| Landing page | Any browser | `apps/landing` |
| Money logic | Shared Dart package | `packages/expense_core` |
| Backend | Supabase | `supabase` |

## Prerequisites
- Git, `jq`, Docker Desktop (for the local Supabase) and the Supabase CLI 3
- Flutter, exactly the version in the root `pubspec.yaml`
- Node.js: the money tests also run as JavaScript, like in a browser
- VS Code with the Claude Code extension (search "Claude Code" in Extensions)
- On Windows, clone the repo first, then follow `docs/SETUP_WINDOWS.md`: Claude Code installs the
  command-line tools for you. Run every command below in Git Bash.

## Quick start
```bash
git clone https://github.com/Ghost6116/FairNex.git && cd FairNex
bash scripts/bootstrap.sh        # checks tools, makes scripts executable, creates config files
supabase start                   # local backend; the first start downloads about 2 GB
```
`supabase start` prints a "Publishable" key. Paste it into `config/dev.json` as `SUPABASE_ANON_KEY`,
and nothing else: the keys called "Secret" never go into a file. Then start one of the apps:
```bash
(cd apps/user_app && flutter run -d chrome --web-port=3000 --dart-define-from-file=../../config/dev.json)
(cd apps/admin_web && flutter run -d chrome --web-port=3001 --dart-define-from-file=../../config/dev.json)
```
Keep the two ports: the browser stores data per address, and the sign-in settings of the local Supabase
name port 3000. Mails from the local Supabase, such as sign-in codes, are never really sent: see
[supabase/README.md](supabase/README.md).

Before you commit, run every check, the same as CI:
```bash
bash scripts/check.sh
```

## How this repo is meant to be built
With Claude Code, phase by phase. Read `docs/WORKFLOW.md` first.

- `CLAUDE.md` — rules Claude Code reads every session
- `MEMORY.md` — where the project stands; updated at the end of each session
- `docs/phases/` — one file per phase, with tasks and a gate to pass
- `docs/diagrams/` — architecture, pipeline, user and admin diagrams (Mermaid)
- `docs/DESIGN.md` — the Figma file, screens, colours and type

## Principles
- Free for everyone, and no data selling.
- Money is exact: integer minor units, shares always add up to the total.
- Private by design: the admin app shows totals and account details, never anyone's expenses, only a
  copy of text that a user reported.
- Works offline.

## License
GNU Affero General Public License v3.0 (AGPL-3.0). See `LICENSE`. Anyone who changes FairNex and
runs it as a service must publish their changes, so every copy stays free and open.
