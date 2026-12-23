---
name: new-migration
description: Create a Supabase SQL migration together with its Row Level Security policies and pgTAP tests.
argument-hint: "[short_snake_case_name]"
disable-model-invocation: true
---

Create a database migration named $ARGUMENTS.

1. Read `docs/DATA_MODEL.md`, `docs/SECURITY_AND_PRIVACY.md` and `supabase/CLAUDE.md`.
2. Run `supabase migration new $ARGUMENTS < /dev/null` (without the redirect it can wait for input
   forever) and write the SQL in the new file: tables, check
   constraints, foreign keys, indexes, `updated_at` triggers, `alter table … enable row level
   security`, and policies for select, insert, update and delete.
3. Add or update pgTAP tests in `supabase/tests/` that prove:
   - a group member can do what they should,
   - a non-member can neither read nor write,
   - an admin role cannot read expense rows, notes, receipts or comments.
4. Run `supabase db reset`, then `supabase test db`. Fix until both pass.
5. Update `docs/DATA_MODEL.md` (and `docs/diagrams/` if relationships changed).
6. Use the security-reviewer agent on the migration and fix what it reports.

Never edit a migration that is already committed; write a new one instead.
