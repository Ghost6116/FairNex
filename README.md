# FairNex

A free, open-source way to split bills with friends, roommates and trip groups. Every feature is
free for everyone: unlimited expenses, multi-currency, receipt scanning, search, charts and export,
with no ads and no Pro tier.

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
- On Windows, run the scripts and hooks from Git Bash or WSL

## Quick start
```bash
git init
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
- Free forever, no ads, no data selling.
- Money is exact: integer minor units, shares always add up to the total.
- Private by design: admins see totals and account details, never anyone's expenses.
- Works offline.

## License
To be chosen (see the open questions in MEMORY.md).
