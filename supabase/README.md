# supabase

FairNex's database, access rules and server functions. `config.jsonc` configures the local Supabase
(CLI 3; older versions used `config.toml`).

```bash
supabase start      # needs Docker; prints the local addresses and keys
supabase stop       # keeps the data
supabase db reset   # empties the local database and applies all migrations again
```

`supabase start` also prints secret keys. They are for local use only, but never paste them into a
file, a chat or a pull request. The apps need only the one called "Publishable", see the root README.

The local Supabase can be reached from other devices on your network. Stop it when you are done,
especially on public Wi-Fi.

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
