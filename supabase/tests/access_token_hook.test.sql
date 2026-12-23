-- Supabase Auth asks this function before it makes a token. FairNex has no passwords.
begin;
\ir support/helpers.psql
select plan(12);

-- The input of the function, as Supabase Auth sends it.
create function tests.token_event(p_method text) returns jsonb
language sql
as $$
  select jsonb_build_object(
    'user_id', '00000000-0000-0000-0000-000000000001',
    'authentication_method', p_method,
    'claims', jsonb_build_object('role', 'authenticated', 'aal', 'aal1',
      'user_metadata', '{"authentication_method": "password"}'::jsonb)
  )
$$;

select is(
  private.check_access_token(tests.token_event('password')),
  '{"error": {"http_code": 403, "message": "password_sign_in_disabled"}}',
  'a sign-in by password is refused'
);
select is(
  private.check_access_token(tests.token_event(method)),
  tests.token_event(method) || '{"claims": {"role": "authenticated", "aal": "aal1"}}',
  format('a token for "%s" only loses the metadata, which a stranger may have filled', method)
)
from unnest(array['otp', 'email/signup', 'magiclink', 'oauth', 'token_refresh', 'totp']) as method;
select is(
  private.check_access_token('{"claims": {}}'), '{"claims": {}}',
  'neither is one without a method'
);

select results_eq(
  $$
    select a.grantee::regrole::text collate "C" from pg_proc p cross join lateral aclexplode(p.proacl) a
    where p.oid = 'private.check_access_token(jsonb)'::regprocedure order by 1
  $$,
  $$ values ('postgres' collate "C"), ('supabase_auth_admin') $$,
  'besides its owner only Supabase Auth may call it'
);
select ok(
  has_schema_privilege('supabase_auth_admin', 'private', 'usage'), 'Supabase Auth can reach it'
);
select is_empty(
  $$
    select what from (
      select c.oid::regclass::text as what
      from pg_class c
      where c.relnamespace in ('private'::regnamespace, 'public'::regnamespace) and c.relkind = 'r'
        and has_table_privilege('supabase_auth_admin', c.oid, 'select, insert, update, delete')
      union all
      select p.oid::regprocedure::text
      from pg_proc p
      where p.pronamespace = 'private'::regnamespace and p.proname <> 'check_access_token'
        and has_function_privilege('supabase_auth_admin', p.oid, 'execute')
    ) as other
  $$,
  'and nothing else in public and private'
);

select tests.create_user('anna@example.com', 'Anna') as anna \gset
select tests.login(:'anna');
select throws_ok(
  $$ select private.check_access_token('{}') $$, '42501',
  'permission denied for function check_access_token', 'a signed-in user cannot call it'
);
reset role;

select * from finish();
rollback;
