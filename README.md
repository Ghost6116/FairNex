# FairNex

Split bills with friends, flatmates and trip groups. Free for everyone, open source.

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
- Git, Flutter (stable channel), Docker Desktop (for the local Supabase), the Supabase CLI, `jq`
- VS Code with the Claude Code extension (search "Claude Code" in Extensions)
- On Windows, follow `docs/SETUP_WINDOWS.md`: Claude Code installs the command-line tools for you
  with `scripts/windows/install-tools.ps1`. Run the scripts and hooks from Git Bash or WSL.

## Quick start
```bash
git clone https://github.com/Ghost6116/FairNex.git && cd FairNex
bash scripts/bootstrap.sh        # checks tools, makes scripts executable, creates config files
supabase start                   # local backend; copy the anon key it prints into config/dev.json
```
Then open the folder in VS Code, open the Claude Code panel and type `/start-phase 0`.
Phase 0 creates the Flutter apps and packages inside the existing folders.

After phase 0:
```bash
cd apps/user_app && flutter run -d chrome --dart-define-from-file=../../config/dev.json
bash scripts/check.sh            # every check, the same as CI
```

## How this repo is meant to be built
With Claude Code, phase by phase. Read `docs/WORKFLOW.md` first.

- `CLAUDE.md` — rules Claude Code reads every session
- `MEMORY.md` — where the project stands; updated at the end of each session
- `docs/phases/` — one file per phase, with tasks and a gate to pass
- `docs/diagrams/` — architecture, pipeline, user and admin diagrams (Mermaid)

## Principles
- Free for everyone, and no data selling.
- Money is exact: integer minor units, shares always add up to the total.
- Private by design: admins see totals and account details, never anyone's expenses.
- Works offline.

## License
GNU Affero General Public License v3.0 (AGPL-3.0). See `LICENSE`. Anyone who changes FairNex and
runs it as a service must publish their changes, so every copy stays free and open.
