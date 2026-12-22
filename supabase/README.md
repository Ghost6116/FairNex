# supabase

Created further by `supabase init` in phase 0 (it adds `config.toml`).

## migrations/
Created with `/new-migration <name>` in Claude Code, or `supabase migration new <name>`.
Committed migrations are history: never edit one, write a new migration instead.
Production applies them only through `.github/workflows/deploy.yml`, after your approval.

## tests/ (pgTAP)
Run with `supabase test db` while the local Supabase is running. CI runs them on every pull
request. Every table needs tests for three callers:
1. a group member: can do what the app needs,
2. a non-member: cannot select, insert, update or delete,
3. an admin: cannot read expense rows, notes, receipts or comments.

Name files by area, for example `rls_groups.test.sql`, `rls_expenses.test.sql`,
`admin_privacy.test.sql`.

## functions/
See `functions/README.md`.
