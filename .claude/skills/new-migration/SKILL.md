---
name: new-migration
description: Create a Supabase SQL migration together with its Row Level Security policies and pgTAP tests.
argument-hint: "[short_snake_case_name]"
disable-model-invocation: true
---

Create a database migration named $ARGUMENTS.

1. Read `docs/DATA_MODEL.md`, `docs/SECURITY_AND_PRIVACY.md`, `supabase/CLAUDE.md`,
   `docs/decisions/0004-sync-and-write-path.md` and `docs/SYNC_CONTRACT.md`.
2. Run `supabase migration new $ARGUMENTS < /dev/null` (without the redirect it can wait for input
   forever) and write the SQL in the new file: tables, check constraints, foreign keys, indexes,
   `alter table … enable row level security`, a select policy and a select grant. Apps only read
   tables: no insert, update or delete policy. Each write is a `security invoker` function in
   `api` (the only schema that the API shows) that calls a `security definer` function in `private`,
   which starts with
   `private.begin_write`. Grant every right by name.
3. Add or update pgTAP tests in `supabase/tests/` that prove:
   - a group member can do what they should,
   - a non-member can neither read nor write, also not through the functions,
   - direct inserts, updates and deletes on the table fail,
   - an admin role cannot read expense rows, notes, receipts or comments.
4. Run `supabase db reset`, then `supabase test db`. Fix until both pass.
5. Update `docs/DATA_MODEL.md` (and `docs/diagrams/` if relationships changed).
6. Use the security-reviewer agent on the migration and fix what it reports.

Never edit a migration that is already committed; write a new one instead.
