# supabase — database, RLS, Edge Functions

Read `docs/DATA_MODEL.md` and `docs/SECURITY_AND_PRIVACY.md` before any change.

## Rules
- Create migrations with `/new-migration <name>` (wraps `supabase migration new`). Never edit a
  committed migration; write a new one.
- Every table: RLS enabled, a policy per operation, pgTAP tests in `tests/` for members,
  non-members and admins.
- Group access goes through the `security definer` helper `is_group_member(group_id)`.
- Admin data only through views named `admin_v_*` and functions named `admin-*`.
- Edge Functions are TypeScript on Deno in `functions/<name>/index.ts`; shared code in
  `functions/_shared/`. Secrets come from `Deno.env.get`.
- Scheduled work (recurring expenses, daily FX fetch) uses pg_cron calling a function.
- Never run `supabase db push` or `supabase link`; production deploys go through GitHub Actions
  after the owner approves.

## Commands
- `supabase start` · `supabase db reset` (re-applies migrations and seed) · `supabase test db`
- `supabase functions serve` to run functions locally
