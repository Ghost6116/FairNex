# Working with Claude Code in VS Code

## One-time setup
1. Install Git and VS Code. In VS Code, open Extensions, search "Claude Code" and install it. Sign
   in when asked.
2. Clone this repo, open the folder in VS Code and accept the recommended extensions
   (`.vscode/extensions.json`).
3. Install the other tools listed under "Prerequisites" in `README.md`. On Windows, follow
   `docs/SETUP_WINDOWS.md` instead.
4. Run `bash scripts/bootstrap.sh`.
5. Answer the open questions at the bottom of `MEMORY.md`.
6. Open the Claude Code panel and type `/start-phase <n>` with the current phase from `MEMORY.md`.

## Every session
1. `/start-phase <n>`, or "continue from MEMORY.md" in the middle of a phase.
2. Use Plan mode for anything bigger than a small fix (type `/plan` or choose Plan in the mode
   menu). Read the plan, comment on it, then accept it.
3. Let Claude build one slice. Review each diff before accepting it.
4. `/check` after each slice.
5. To try the slice yourself, start the app as in the root [README](../README.md#quick-start). Sign-in codes
   of the local Supabase appear in a local mailbox, see [supabase/README.md](../supabase/README.md).
6. After money changes: "use the money-reviewer agent on this change". After database, Edge
   Function or admin changes: "use the security-reviewer agent".
7. `/update-memory` before you stop. Commit on a branch, push, open a pull request. CI runs the
   same checks again; merge when it is green.

## Your commands
| Command | What it does |
| --- | --- |
| `/start-phase <n>` | Reads MEMORY.md and the phase file, checks the previous gate, plans, builds slice by slice |
| `/check` | Runs `scripts/check.sh` (format, analyze, tests, RLS tests) and fixes failures |
| `/new-migration <name>` | Creates a migration with access rules, write functions and pgTAP tests, then runs them |
| `/update-memory` | Writes progress, decisions, gotchas and the next step into MEMORY.md |

## Reviewer agents
| Agent | Use it after |
| --- | --- |
| `money-reviewer` | Any change to amounts, splits, balances, settlements or currency |
| `security-reviewer` | Any migration, RLS policy, Edge Function or admin app change |

They run with a fresh context and only read, so they judge the code without the reasoning that
produced it.

## Guard rails already set up
- `.claude/settings.json` allows the usual build and test commands without asking, asks before
  commits, pushes, Figma calls and `supabase functions deploy`, and blocks the usual force-push
  commands, reading secrets, `supabase db push`, `link` and `config push`, and any Supabase command
  with an option that names a hosted project, such as `--remote`.
- `.claude/hooks/protect-files.sh` blocks edits to secrets, signing keys, generated Dart files and
  committed migrations. `.claude/hooks/format-dart.sh` formats Dart files after each edit.
- `.claude/rules/` adds Dart style rules for `.dart` files, design rules for app_ui and both apps,
  and privacy rules for `supabase/` and `apps/admin_web/`.

## Habits that help
- One slice per session; start a fresh conversation for an unrelated task.
- When Claude repeats a mistake, add one line to the right CLAUDE.md instead of correcting it
  every time.
- Never paste keys or passwords into the chat.
- Keep CLAUDE.md under 200 lines and MEMORY.md under about 120.
- Update `docs/diagrams/` when a flow changes; Claude reads them as text.
