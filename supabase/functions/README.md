# Edge Functions

One folder per function, TypeScript on Deno: `functions/<name>/index.ts`. Shared helpers go in
`functions/_shared/` (auth check, role check, audit log, input validation, rate limit).

Planned functions:
| Function | Phase | Purpose |
| --- | --- | --- |
| `fx-daily` | 3 | Fetch daily currency rates into `fx_rates` (run by pg_cron) |
| `push-notify` | 2 | Send push through Firebase Cloud Messaging |
| `recurring-run` | 2 | Create the next instance of recurring expenses (run by pg_cron) |
| `account-export` | 4 | Export all of a user's data |
| `account-delete` | 4 | Anonymise and delete an account |
| `admin-me` | 4 | Return the caller's admin role |
| `admin-*` | 4 | One per admin module; each checks the role and writes `admin_audit_log` |
