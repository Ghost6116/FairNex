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

**Keys.** A function that needs the secret key reads it from `SUPABASE_SECRET_KEYS`, which Supabase fills in by
itself (a JSON object, name to key). `docs/HOSTED_TEST_SETUP.md` switches the old keys off, so the key in
`SUPABASE_SERVICE_ROLE_KEY` is refused there. Test each function against the hosted project before relying on it.
