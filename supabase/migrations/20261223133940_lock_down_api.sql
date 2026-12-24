-- Nothing in the database is open to the apps until a migration grants it.
-- anon: not signed in. authenticated: signed in. service_role: Edge Functions.

-- What later migrations create in public.
alter default privileges for role postgres in schema public
  revoke all on tables from anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  revoke all on sequences from anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  revoke all on functions from anon, authenticated, service_role;

-- Postgres lets everybody (PUBLIC) call a new function. That default belongs to the role, so it can
-- only be removed without "in schema". It then counts for every schema, also for private.
alter default privileges for role postgres revoke execute on functions from public;

-- What is already there. Empty today, but a hosted project may start with something in public.
revoke all on all tables in schema public from public, anon, authenticated, service_role;
revoke all on all sequences in schema public from public, anon, authenticated, service_role;
revoke all on all routines in schema public from public, anon, authenticated, service_role;

-- For tables and functions the API must not show. It is not in "schemas" in config.jsonc.
-- Signed-in users may enter it, because functions and policies in public call functions in here.
-- Each of those functions still needs its own grant.
create schema private;
grant usage on schema private to authenticated;
