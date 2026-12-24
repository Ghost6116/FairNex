-- Checks that read the catalog of the database, so they also guard every table, view and function that
-- a later migration adds to public, private or api. A failing check prints the names of the objects that break
-- the rule. Policies on storage.objects and realtime.messages are tested where they are added.
begin;
\ir support/helpers.psql
select plan(37);

select has_extension('pg_catalog', 'pg_cron', 'pg_cron is enabled');
select has_extension('extensions', 'pg_net', 'pg_net is enabled');

-- What the checks look at. ---------------------------------------------------------------------------

-- The checks skip what belongs to an extension, because we cannot change that. Instead, no extension
-- may live in our schemas: in public, the API roles would get all rights on it.
select is_empty(
  $$
    select extname from pg_extension
    where extnamespace in ('public'::regnamespace, 'private'::regnamespace, 'api'::regnamespace)
  $$,
  'no extension is installed in public, private or api'
);

select is_empty(
  $$
    select nspname from pg_namespace
    where nspowner = 'postgres'::regrole and nspname !~ '^pg_'
      and nspname not in ('private', 'api', 'extensions', '_realtime', 'supabase_migrations', 'tests')
  $$,
  'no other schema of our own, because these checks would not see it'
);

-- Tables, views and sequences. relkind: r and p table, v view, m materialized view, f foreign table,
-- S sequence.
create temp view our_relations as
select c.*, n.nspname, format('%I.%I', n.nspname, c.relname) as name
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname in ('public', 'private', 'api')
  and c.relkind in ('r', 'p', 'v', 'm', 'f', 'S')
  and not exists (
    select from pg_depend d
    where d.classid = 'pg_class'::regclass and d.objid = c.oid and d.deptype = 'e'
  );

-- Every right somebody was given on them, on the whole object or on one column.
create temp view our_rights as
select r.nspname, r.relkind, a.grantee, a.privilege_type,
  format('%s on %s for %s', a.privilege_type, r.name || r.column_name,
    case a.grantee when 0 then 'PUBLIC' else a.grantee::regrole::text end) as what
from (
  select nspname, relkind, name, '' as column_name, relacl as acl from our_relations
  union all
  select o.nspname, o.relkind, o.name, format('.%I', t.attname), t.attacl
  from our_relations o
  join pg_attribute t on t.attrelid = o.oid and not t.attisdropped
) r
cross join lateral aclexplode(r.acl) a;

-- Functions and procedures. Without a list of rights (proacl), Postgres lets everybody call them.
create temp view our_functions as
select p.*, n.nspname,
  format('%I.%I(%s)', n.nspname, p.proname, pg_get_function_identity_arguments(p.oid)) as name,
  coalesce(p.proacl, acldefault('f', p.proowner)) as acl
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname in ('public', 'private', 'api')
  and not exists (
    select from pg_depend d
    where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e'
  );

-- What the API shows. --------------------------------------------------------------------------------

select is(
  (
    select string_agg(setting, ', ') from pg_db_role_setting s cross join lateral unnest(s.setconfig) as setting
    where s.setrole = 'authenticator'::regrole and setting like 'pgrst.db_schemas=%'
  ),
  'pgrst.db_schemas=api',
  'the API shows the schema api and no other, whatever the settings of the project say'
);

-- Every table and view also has a type. That leaves enums, domains and the like.
select is_empty(
  $$
    select name from our_relations where nspname = 'api'
    union all
    select typname from pg_type where typnamespace = 'api'::regnamespace
  $$,
  'api holds no table, view, sequence or type, only functions'
);

select is_empty(
  $$
    select distinct name from our_functions f
    cross join lateral unnest(array[f.prorettype] || f.proargtypes::oid[] || f.proallargtypes) as used
    join pg_type t on t.oid = used
    left join pg_type element on element.oid = t.typelem
    where f.nspname = 'api' and 'c' in (t.typtype, element.typtype)
  $$,
  'no function in api takes or returns the row of a table'
);

select is_empty(
  $$ select name from our_functions where nspname = 'api' and (prokind <> 'f' or prosecdef) $$,
  'every function in api runs with the rights of the caller'
);

-- Tables and views. ----------------------------------------------------------------------------------

select is_empty(
  $$ select name from our_relations where relkind in ('r', 'p') and not relrowsecurity $$,
  'every table in public and private has row level security (in private as a second barrier: '
  'the API roles have no rights there anyway)'
);

select is_empty(
  $$
    select name from our_relations
    where nspname = 'public' and relkind = 'v' and not coalesce((
      select option_value::boolean from pg_options_to_table(reloptions)
      where option_name = 'security_invoker'
    ), false)
  $$,
  'every view in public has security_invoker, so it obeys the policies of its tables'
);

select is_empty(
  $$ select name from our_relations where nspname = 'public' and relkind in ('m', 'f') $$,
  'no materialized view or foreign table in public, because they cannot have policies'
);

select is_empty(
  $$
    select what from our_rights
    where grantee in (0, 'anon'::regrole, 'service_role'::regrole)
  $$,
  'PUBLIC, anon and service_role have no right on any table, column or sequence'
);

select is_empty(
  $$
    select what from our_rights
    where grantee = 'authenticated'::regrole
      and not (nspname = 'public' and relkind <> 'S' and privilege_type = 'SELECT')
  $$,
  'authenticated may only read tables and views in public'
);

-- Whatever belongs to a group is only for its members. Another rule for a new table needs a test of its own.
select is_empty(
  $$
    select o.name from our_relations o
    where o.nspname = 'public' and o.relkind = 'r'
      and exists (select from pg_attribute where attrelid = o.oid and attname = 'group_id' and not attisdropped)
      and not exists (
        select from pg_policies
        where schemaname = o.nspname and tablename = o.relname
        having count(*) = 1 and bool_and(cmd = 'SELECT' and permissive = 'PERMISSIVE'
          and roles = '{authenticated}' and qual ~ '^\(group_id = ANY \(ARRAY\( SELECT private\.my_group_ids\(\)')
      )
  $$,
  'every table with a group_id has one policy: its members may read'
);

select is_empty(
  $$
    select format('%s on %s', conname, conrelid::regclass) from pg_constraint
    where contype = 'f' and confrelid in (
        select oid from our_relations
        where nspname = 'public' and name in ('public.expenses', 'public.group_members', 'public.settlements')
      )
      and pg_get_constraintdef(oid) not like '%group_id)%group_id)%'
  $$,
  'every foreign key to an expense, a member or a payment includes the group, so nothing points into another one'
);

select is_empty(
  $$
    select format('%s on %s', role, c.oid::regclass)
    from pg_class c
    cross join unnest(array['anon', 'authenticated', 'service_role']) as role
    where c.relnamespace = 'auth'::regnamespace and c.relkind in ('r', 'p', 'v', 'm', 'f')
      and has_any_column_privilege(role, c.oid, 'select, insert, update, references')
  $$,
  'the API roles have no right on any table or column in auth, where the email addresses are'
);

select is_empty(
  $$
    select format('%s in %s', member::regrole, roleid::regrole) from pg_auth_members
    where member in ('anon'::regrole, 'authenticated'::regrole, 'service_role'::regrole)
  $$,
  'the API roles get no rights through another role'
);

select is_empty(
  $$
    select role from unnest(array['anon', 'authenticated', 'service_role']) as role
    cross join unnest(array['public', 'private', 'api']) as schema
    where has_schema_privilege(role, schema, 'create')
  $$,
  'the API roles cannot create anything in public, private or api'
);

-- Functions. -----------------------------------------------------------------------------------------

select is_empty(
  $$ select name from our_functions where nspname = 'public' $$,
  'public holds no function: what the apps call is in api, everything else in private'
);

select is_empty(
  $$
    select name from our_functions
    where prokind <> 'a' -- an aggregate cannot have settings
      and not coalesce('search_path=""' = any (proconfig), false)
  $$,
  'every function has an empty search_path'
);

select is_empty(
  $$
    select distinct name from our_functions
    cross join lateral aclexplode(acl) a
    where a.grantee in (0, 'anon'::regrole, 'service_role'::regrole)
  $$,
  'PUBLIC, anon and service_role may not call any function'
);

-- Every function that a signed-in user may call. The API does not show those in private: the functions in api and
-- the policies use them, with the rights of the user. They check the caller themselves, because
-- "security definer" skips the policies. A new name in this list needs a test with a stranger.
-- "v" is volatile: it writes. "s" is stable: everything that one answer reads is from the same moment. "i" is
-- immutable: it reads nothing.
select set_eq(
  $$
    select distinct format('%s %I.%I', provolatile, nspname, proname) from our_functions
    cross join lateral aclexplode(acl) a
    where a.grantee = 'authenticated'::regrole
  $$,
  array[
    'v api.save_profile', 'v private.save_profile',
    'v api.save_group', 'v private.save_group',
    'v api.save_group_member', 'v private.save_group_member',
    'v api.save_expense', 'v private.save_expense',
    'v api.add_settlement', 'v private.add_settlement',
    'v api.remove_group_member', 'v private.remove_group_member',
    'v api.delete_group', 'v private.delete_group',
    'v api.request_friend', 'v private.request_friend',
    'v api.answer_friend_request', 'v private.answer_friend_request',
    'v api.remove_friend', 'v private.remove_friend',
    's api.sync_overview', 's private.sync_epoch',
    's private.my_friends', 's private.my_friend_requests',
    's api.sync_group', 's private.members_with_names',
    's private.my_group_ids',
    'i private.avatar_owner', 's private.sees_avatar'
  ],
  'signed-in users may call these functions and no other'
);

-- Rights on what comes later. ------------------------------------------------------------------------

select is_empty(
  $$
    select format('%s for %s', a.privilege_type,
      case a.grantee when 0 then 'PUBLIC' else a.grantee::regrole::text end)
    from pg_namespace n
    cross join lateral aclexplode(coalesce(n.nspacl, acldefault('n', n.nspowner))) a
    where n.nspname in ('private', 'api')
      and (a.grantee in (0, 'anon'::regrole, 'service_role'::regrole)
        or (a.grantee = 'authenticated'::regrole and a.privilege_type <> 'USAGE'))
  $$,
  'of the API roles only authenticated may enter the schemas private and api'
);

select is_empty(
  $$
    with defaults as (
      select defaclnamespace, defaclobjtype, defaclacl
      from pg_default_acl
      where defaclrole = 'postgres'::regrole
        and defaclnamespace in (0, 'public'::regnamespace, 'private'::regnamespace, 'api'::regnamespace)
        and defaclobjtype in ('r', 'S', 'f')
      union all
      -- Without an entry for all schemas (0) the built-in rule counts: everybody may call functions.
      select 0, 'f', acldefault('f', 'postgres'::regrole)
      where not exists (
        select from pg_default_acl
        where defaclrole = 'postgres'::regrole and defaclnamespace = 0 and defaclobjtype = 'f'
      )
    )
    select format('%s on new %s in %s for %s', a.privilege_type,
      case d.defaclobjtype when 'r' then 'tables' when 'S' then 'sequences' else 'functions' end,
      case d.defaclnamespace when 0 then 'all schemas' else d.defaclnamespace::regnamespace::text end,
      case a.grantee when 0 then 'PUBLIC' else a.grantee::regrole::text end)
    from defaults d
    cross join lateral aclexplode(d.defaclacl) a
    where a.grantee in (0, 'anon'::regrole, 'authenticated'::regrole, 'service_role'::regrole)
  $$,
  'by default nobody gets a right on what postgres creates in public, private and api'
);

-- The same in practice. These objects break the rules above on purpose, so they come after the checks.
create table public.new_table (id int);
create view public.new_view as select 1 as id;
create sequence public.new_sequence;
create function public.new_function() returns int language sql return 1;
create function private.new_function() returns int language sql return 1;
create table api.new_table (id int);
create function api.new_function() returns int language sql return 1;

select is_empty(
  $$
    select format('%s may use %s', role, object)
    from unnest(array['anon', 'authenticated', 'service_role']) as role
    cross join lateral (
      select object, has_table_privilege(role, object,
        'select, insert, update, delete, truncate, references, trigger, maintain')
      from unnest(array['public.new_table', 'public.new_view', 'api.new_table']) as object
      union all
      select 'public.new_sequence',
        has_sequence_privilege(role, 'public.new_sequence', 'usage, select, update')
      union all
      select object, has_function_privilege(role, object, 'execute')
      from unnest(array['public.new_function()', 'private.new_function()', 'api.new_function()']) as object
    ) as access (object, allowed)
    where allowed
  $$,
  'a new table, view, sequence and function is closed for every API role'
);

-- The helpers, and acting as a user. These also prove that pgTAP works for the API roles. ------------

select throws_ok(
  $$ select tests.login('00000000-0000-0000-0000-000000000001') $$,
  'P0002', null, 'tests.login refuses an unknown user'
);

select tests.create_user('Anna@Example.com', 'Anna') as anna \gset
select tests.login(:'anna');
select is(current_user::text, 'authenticated', 'tests.login takes the role authenticated');
select is(auth.uid(), :'anna'::uuid, 'tests.login signs in this user');
select is(auth.jwt() ->> 'email', 'anna@example.com', 'tests.login takes the email from auth.users');
select throws_ok(
  'select * from auth.users', '42501', 'permission denied for table users',
  'authenticated cannot read auth.users'
);
select throws_ok(
  'select * from public.new_table', '42501', 'permission denied for table new_table',
  'authenticated cannot read a table without a grant'
);

select tests.login_anon();
select is(current_user::text, 'anon', 'tests.login_anon takes the role anon');
select is(auth.uid(), null, 'tests.login_anon signs the user out');
select throws_ok(
  'select * from auth.users', '42501', 'permission denied for table users',
  'anon cannot read auth.users'
);
select throws_ok(
  'select private.new_function()', '42501', 'permission denied for schema private',
  'anon cannot enter the schema private'
);
select throws_ok(
  'select api.new_function()', '42501', 'permission denied for schema api', 'nor the schema api'
);

reset role;
select is(current_user::text, 'postgres', 'reset role goes back to postgres');

select * from finish();
rollback;
