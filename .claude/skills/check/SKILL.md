---
name: check
description: Run every quality check (format, analyze, unit and widget tests, database RLS tests) and fix the failures. Use after each slice of work and before every commit.
allowed-tools: Bash(bash scripts/check.sh *) Read Edit
---

Run the full check and make it green.

1. Run `bash scripts/check.sh`.
2. If everything passes, say so in one line and stop.
3. If something fails, group the failures by cause and fix the cause. Change a test only when the
   test itself is wrong, and say why.
4. Never skip, delete or weaken a test to make it pass. Never lower test coverage of
   `packages/expense_core`.
5. Run the check again until it passes, then list what failed and what you changed.
6. If the local database is not running, tell me to run `supabase start`; do not skip the
   database tests silently.
