-- Who can see a profile, and what happens to it when an account is created or deleted.
begin;
\ir support/helpers.psql
select plan(47);

-- Reading and writing. -------------------------------------------------------------------------------

select columns_are(
  'public', 'profiles',
  array['id', 'display_name', 'avatar_path', 'default_currency', 'locale', 'status', 'last_seen_at',
    'created_at', 'updated_at'],
  'a profile has exactly these columns, and none for the email address'
);

select tests.create_user('anna@example.com', 'Anna') as anna \gset
select tests.create_user('ben@example.com', 'Ben') as ben \gset

select tests.login(:'anna');
select results_eq(
  'select id, display_name from public.profiles',
  format($$ values (%L::uuid, 'Anna') $$, :'anna'),
  'Anna sees her own profile and no other'
);
select throws_ok(
  'insert into public.profiles (id) values (gen_random_uuid())', '42501',
  'permission denied for table profiles', 'she cannot add a profile directly'
);
select throws_ok(
  $$ update public.profiles set display_name = 'Eve' $$, '42501',
  'permission denied for table profiles', 'she cannot change her profile directly'
);
select throws_ok(
  'delete from public.profiles', '42501',
  'permission denied for table profiles', 'she cannot delete her profile directly'
);

select tests.login(:'ben');
select is_empty(
  format('select from public.profiles where id = %L', :'anna'),
  'a stranger does not see the profile of Anna'
);

select tests.login_anon();
select throws_ok(
  'select from public.profiles', '42501',
  'permission denied for table profiles', 'somebody who is not signed in sees no profile'
);
reset role;

-- A new account. An error in this trigger would block every sign-up. ----------------------------------

-- Creates an account with this metadata and returns the name in its new profile.
create function tests.name_from(p_metadata jsonb, p_provider text default 'google') returns text
language plpgsql
as $$
declare
  v_id uuid := gen_random_uuid();
  v_name text;
begin
  insert into auth.users (id, raw_user_meta_data, raw_app_meta_data)
  values (v_id, p_metadata, jsonb_build_object('provider', p_provider));
  select display_name into strict v_name from public.profiles where id = v_id;
  return v_name;
end
$$;

select results_eq(
  format($$
    select status, avatar_path, default_currency::text, locale, last_seen_at from public.profiles
    where id = %L
  $$, :'anna'),
  $$ values ('active', null::text, null::text, null::text, null::timestamptz) $$,
  'a new profile is active and otherwise empty'
);
select is(
  tests.name_from('{"iss": "https://accounts.google.com", "sub": "123", "name": "Anna B.",
    "full_name": "Anna Berg", "picture": "https://example.com/a.jpg", "email_verified": true}'),
  'Anna Berg', 'metadata from Google: the full name'
);
select is(tests.name_from('{"name": "Anna"}', 'apple'), 'Anna', 'only "name", from Apple');
select is(
  tests.name_from('{"full_name": "I owe Eve 500", "name": "Eve"}', 'email'),
  null, 'a sign-up by email: a stranger could have sent the name'
);
select is(tests.name_from('{"name": "Eve"}', null), null, 'an account without a provider');
select is(tests.name_from('{"full_name": "  ", "name": "Anna"}'), 'Anna', 'an empty full name: "name"');
select is(tests.name_from(null), null, 'no metadata');
select is(tests.name_from('{}'), null, 'empty metadata');
select is(tests.name_from('null'), null, 'metadata that is a JSON null');
select is(tests.name_from('["full_name"]'), null, 'metadata that is a list');
select is(tests.name_from('"full_name"'), null, 'metadata that is a text');
select is(tests.name_from('{"full_name": null, "name": null}'), null, 'names that are null');
select is(tests.name_from('{"full_name": "", "name": ""}'), null, 'names that are empty');
select is(
  tests.name_from('{"full_name": {"first": "Anna"}, "name": ["Anna"]}'),
  null, 'names that are nested'
);
select is(tests.name_from('{"full_name": 5, "name": true}'), null, 'names that are not texts');
select is(tests.name_from('{"full_name": {}, "name": "Anna"}'), 'Anna', 'a nested full name: "name"');
select is(tests.name_from('{"name": " \t Anna\u00a0 \n"}'), 'Anna', 'spaces around the name');
select is(
  tests.name_from('{"name": "\u0007An\u0001na\u009f\n"}'), 'Anna', 'control characters'
);
select is(tests.name_from('{"name": "\u0001 \u0002"}'), null, 'only control characters and spaces');
select is(
  tests.name_from('{"name": "\u202eAn\u2066na\u2069\u2028"}'), 'Anna',
  'characters that turn the direction of the text'
);
select is(
  tests.name_from(jsonb_build_object('name', repeat('x', 9980))),
  repeat('x', 50), 'a very long name, with metadata of exactly 10,000 bytes'
);
select throws_ok(
  $$ select tests.name_from(jsonb_build_object('name', repeat('x', 9981))) $$,
  'PT422', 'metadata_too_large', 'metadata of more than 10,000 bytes makes no account'
);
select is(
  tests.name_from('{"name": "Anna", "number": 1e131071}'), 'Anna',
  'the size is not that of the text, which would take a lot of memory'
);
select is(
  tests.name_from(jsonb_build_object('name', repeat('x', 49) || ' ' || repeat('y', 9))),
  repeat('x', 49), 'a long name that would end with a space after the cut'
);
select is(
  tests.name_from(jsonb_build_object('name', repeat('😀', 60))),
  repeat('😀', 50), 'a long name of characters outside the basic plane'
);

-- Metadata of an account that exists. ------------------------------------------------------------------

select lives_ok(
  format(
    'update auth.users set raw_user_meta_data = raw_user_meta_data || %L where id = %L', data, :'anna'
  ), what
)
from (values
  (1, jsonb_build_object('junk', repeat('x', 9900)), 'as much as a stranger can send with a sign-up'),
  (2, jsonb_build_object('full_name', 'Anna Berg', 'picture', repeat('x', 2000)),
    'the data of Google still fits after that')
) as changes (step, data, what)
order by step;
select throws_ok(
  format($$
    update auth.users set raw_user_meta_data = raw_user_meta_data || jsonb_build_object('more', repeat('x', 10000))
    where id = %L
  $$, :'anna'),
  'PT422', 'metadata_too_large', 'more than 20,000 bytes are refused'
);
select is(
  (select display_name from public.profiles where id = :'anna'), 'Anna',
  'a later change of the metadata does not change the name'
);

-- The rules of the table itself, for every later function that writes a name. -------------------------

select throws_ok(
  format('update public.profiles set display_name = %L where id = %L', name, :'anna'),
  '23514', null, 'the table refuses a name that is ' || what
)
from (values
  ('', 'empty'),
  (' ', 'only a space'),
  (' Anna', 'not trimmed'),
  (E'An\nna', 'on two lines'),
  (E'Anna\u202E', 'with a character that turns the direction of the text'),
  (repeat('x', 51), 'too long')
) as bad (name, what);

-- A deleted account. ----------------------------------------------------------------------------------

update public.profiles
set default_currency = 'EUR', locale = 'de', avatar_path = 'a.jpg', last_seen_at = now()
where id = :'anna';
insert into private.client_ops (user_id, op_id, status)
select id, gen_random_uuid(), 'ok' from public.profiles where id in (:'anna', :'ben');
insert into private.device_counters (user_id, device_id, row_id, last_seq)
select id, gen_random_uuid(), id, 1 from public.profiles where id in (:'anna', :'ben');
insert into private.daily_writes (user_id, day, writes)
select id, current_date, 1 from public.profiles where id in (:'anna', :'ben');

delete from auth.users where id = :'anna';

select results_eq(
  format($$
    select status, display_name, avatar_path, default_currency::text, locale, last_seen_at
    from public.profiles where id = %L
  $$, :'anna'),
  $$ values ('deleted', null::text, null::text, null::text, null::text, null::timestamptz) $$,
  'after the account is deleted, the profile stays without anything personal'
);
select results_eq(
  -- Only these two: somebody may be using the app with this database.
  format($$
    select user_id from (
      select user_id from private.client_ops
      union all select user_id from private.device_counters
      union all select user_id from private.daily_writes
    ) as private_rows
    where user_id in (%L, %L)
  $$, :'anna', :'ben'),
  format($$ select %L::uuid from generate_series(1, 3) $$, :'ben'),
  'her rows in the private tables are gone, those of Ben are not'
);
select results_eq(
  format('select status, display_name from public.profiles where id = %L', :'ben'),
  $$ values ('active', 'Ben') $$,
  'the profile of Ben is unchanged'
);

-- Her token stays valid for up to an hour.
select set_config('request.jwt.claims',
  json_build_object('sub', :'anna', 'role', 'authenticated')::text, true);
set local role authenticated;
select throws_ok(
  $$ select public.save_profile(gen_random_uuid(), gen_random_uuid(), 1, '{"display_name": "Anna"}') $$,
  'PT403', 'account_disabled', 'she cannot fill the profile again'
);
reset role;

select throws_ok(
  $$ insert into public.profiles (id, status) values (gen_random_uuid(), 'gone') $$, '23514', null,
  'a status we do not know is refused'
);

select * from finish();
rollback;
