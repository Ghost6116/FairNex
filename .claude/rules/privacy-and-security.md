---
paths:
  - "supabase/**"
  - "apps/admin_web/**"
---

# Privacy and security rules (database, Edge Functions, admin app)

- Every new table ships in the same change with: `enable row level security`, policies for
  select, insert, update and delete, and pgTAP tests for members, non-members and admins.
- Never write a policy that exposes all rows of user data (`using (true)` on user tables).
- Admin Edge Functions follow one order: verify the JWT, look up `admin_users`, check the role for
  this action, do the work, insert into `admin_audit_log`, return. Anything else returns 403.
- Admin responses contain aggregate views and account metadata only. Never expense amounts,
  descriptions, notes, receipts or comments, except items attached to a user report.
- Secrets come from `Deno.env.get(...)`. Never hard-code or log them. Never log emails or tokens.
- Validate every input (type, length, allowed values) at the top of each function.
- Committed migrations are history. Change the schema with a new migration.
- Read `docs/SECURITY_AND_PRIVACY.md` and `docs/diagrams/admin_diagram.md` before admin work.
