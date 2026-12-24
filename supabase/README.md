# supabase

FairNex's database, access rules and server functions. `config.jsonc` configures the local Supabase
(CLI 3; older versions used `config.toml`).

```bash
supabase start      # needs Docker; prints the local addresses and keys
supabase stop       # keeps the data
supabase db reset   # empties the local database and applies all migrations again
```

- **Mails** never leave your computer. Read them, for example one with a sign-in code, at
  http://127.0.0.1:54324 (Mailpit).
- **Settings:** a change in `config.jsonc` or in a mail template needs `supabase stop` and
  `supabase start`. A reset is not enough. The sign-in settings there are only for the local Supabase; the
  hosted project gets its own by hand ([phase 2](../docs/phases/phase-2-social.md)). One exception: a migration
  sets which schemas the API shows, and that wins over `api.schemas`.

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
1. a group member: can read and write what the app needs, only through the functions in the schema `api`,
2. a non-member: cannot read, and every function refuses them,
3. an admin: cannot read expense rows, notes, receipts or comments.

Why apps reach only functions: [decision 0004](../docs/decisions/0004-sync-and-write-path.md).

Name files by area, for example `rls_groups.test.sql`, `rls_expenses.test.sql`,
`admin_privacy.test.sql`.

## functions/
See `functions/README.md`.
