# supabase — database, RLS, Edge Functions

Read `docs/DATA_MODEL.md` and `docs/SECURITY_AND_PRIVACY.md` before any change.

## Rules
- Create migrations with `/new-migration <name>` (wraps `supabase migration new`). Never edit a
  committed migration; write a new one.
- Every table: RLS enabled, a select policy and a select grant, pgTAP tests in `tests/` for members,
  non-members and admins. No insert, update or delete policy. The select policy is the second wall:
  apps reach tables only through functions.
- The API shows only the schema `api`: functions, never a table or a view. New API functions go there.
  A migration sets this, not `config.jsonc` or the dashboard.
- Writes go through `api.save_x`, a `security invoker` wrapper around the `security definer` function
  `private.save_x`, which starts with `private.begin_write`. Tests prove that direct writes fail. The
  protocol is in `docs/decisions/0004-sync-and-write-path.md`; the exact keys, answers and errors are in
  `docs/SYNC_CONTRACT.md`. A change there is a change of the migration, the app and its fake server.
- New tables and functions give no rights to anyone. Grant each right by name, never to `anon`,
  `service_role` or `public`. `tests/init.test.sql` checks this for every object.
- Helpers, counters and logs live in the schema `private`, which the API does not show.
- Group access goes through `security definer` helpers in `private`. Policies use
  `group_id = any (array(select private.my_group_ids()))`, which runs once per query. Functions use
  `private.is_group_member(group_id)`.
- Admin data only through views named `admin_v_*` and functions named `admin-*`.
- Edge Functions are TypeScript on Deno in `functions/<name>/index.ts`; shared code in
  `functions/_shared/`. Secrets come from `Deno.env.get`.
- Scheduled work (recurring expenses, daily FX fetch) uses pg_cron calling a function.
- Never run `supabase db push`, `supabase link` or `supabase config push`; production deploys go
  through GitHub Actions after the owner approves.
- `config.jsonc` is for the local stack: some sign-in settings are made for localhost. The hosted
  project gets its settings by hand, so a change here also needs a line in
  `docs/phases/phase-2-social.md`. One exception: `functions.<name>` settings such as `verify_jwt`
  also apply when CI deploys, so never turn `verify_jwt` off just for local testing. Analytics stays
  off: on Windows it needs Docker's control port open without a password.

## Commands
- `supabase start --agent no > /dev/null` starts without printing the keys
- `supabase db reset` (re-applies migrations and seed) · `supabase test db`
- After a change in `config.jsonc`: `supabase stop`, then the start command above. A reset is not enough.
- `supabase functions serve` to run functions locally
