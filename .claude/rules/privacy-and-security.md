---
paths:
  - "supabase/**"
  - "apps/admin_web/**"
---

# Privacy and security rules (database, Edge Functions, admin app)

- Tables are read-only for apps. Every new table ships in the same change with: `enable row level
  security`, a select policy and a select grant (none in the schema `private`), and pgTAP tests for
  members, non-members and admins.
- Every write goes through a database function: a `security invoker` wrapper in `public`, the work in
  a `security definer` function in `private` that starts with `private.begin_write`. Tests prove that
  direct inserts, updates and deletes fail, and that a stranger cannot use the function. See
  `docs/decisions/0004-sync-and-write-path.md`.
- Every function has `set search_path = ''` and an explicit `grant execute`. Nothing is granted to
  `anon`, `service_role` or `public`.
- Never write a policy that exposes all rows of user data (`using (true)` on user tables).
- Admin Edge Functions follow one order: verify the JWT, look up `admin_users`, check the role for
  this action, do the work, insert into `admin_audit_log`, return. Anything else returns 403.
- Admin responses contain aggregate views and account metadata only. Never expense amounts,
  descriptions, notes, receipts or comments, except items attached to a user report.
- Secrets come from `Deno.env.get(...)`. Never hard-code or log them. Never log emails or tokens.
- Validate every input (type, length, allowed values) at the top of each function.
- Committed migrations are history. Change the schema with a new migration.
- Read `docs/SECURITY_AND_PRIVACY.md` and `docs/diagrams/admin_diagram.md` before admin work.
