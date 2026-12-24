-- save_group and save_group_member. The steps that every write takes are tested in write_path.test.sql.
begin;
\ir support/helpers.psql
select plan(141);

select tests.create_user('ana@example.com', 'Ana Silva', 'a11a0000-0000-4000-8000-000000000001') as ana \gset
select tests.create_user('ben@example.com', 'Ben Roth', 'b0b00000-0000-4000-8000-000000000002') as ben \gset
select tests.create_user('cleo@example.com', 'Cleo Marin') as cleo \gset
\set trip 60000000-0000-4000-8000-000000000003
\set home 61000000-0000-4000-8000-000000000000
\set tom 70000000-0000-4000-8000-000000000001

-- A group as the signed-in user gets it, without the times.
create function tests.group_of(p_group_id uuid) returns jsonb language sql
as $$ select api.sync_group(p_group_id) -> 'group' #- '{created_at}' #- '{updated_at}' $$;
-- Saves a member of the trip.
create function tests.save_member(p jsonb, p_group_id uuid default '60000000-0000-4000-8000-000000000003')
returns jsonb language sql
as $$ select tests.write('save_group_member', jsonb_build_object('group_id', p_group_id) || p) $$;
-- The placeholders of the trip, each with its number.
create function tests.names() returns text language sql
as $$
  select string_agg(format('%s %s', placeholder_name, rev), ', ' order by placeholder_name)
  from public.group_members
  where group_id = '60000000-0000-4000-8000-000000000003' and placeholder_name is not null
    and deleted_at is null
$$;
-- What the signed-in user gets for a change of the trip and for a new member in it.
create function tests.refused(p_key text, p_who text) returns setof text
language sql
as $$
  select throws_ok(
    format('select tests.write(%L, %L)', function, payload), 'PT403', p_key, p_who || ': ' || function
  )
  from (values
    ('save_group', '{"id": "60000000-0000-4000-8000-000000000003", "name": "Eve was here"}'),
    ('save_group_member', '{"group_id": "60000000-0000-4000-8000-000000000003",
      "id": "70000000-0000-4000-8000-000000000009", "placeholder_name": "Eve"}')
  ) as writes (function, payload)
$$;
grant execute on function
  tests.group_of(uuid), tests.save_member(jsonb, uuid), tests.names(), tests.refused(text, text)
  to authenticated;

-- A new group. ----------------------------------------------------------------------------------------

select tests.login(:'ana');
select is(
  tests.write('save_group', '{"id": "60000000-0000-4000-8000-000000000003",
    "name": " Lisbon Trip ", "type": "trip", "default_currency": "EUR"}'),
  '{"status": "ok", "rev": 1}', 'a new group has the number 1'
);
select is(
  tests.group_of(:'trip'),
  '{"id": "60000000-0000-4000-8000-000000000003", "name": "Lisbon Trip", "type": "trip", "rev": 1,
    "default_currency": "EUR", "simplify_debts": false, "created_by": "a11a0000-0000-4000-8000-000000000001"}',
  'its name has no spaces around it, and debts are not simplified'
);
select results_eq(
  'select id, user_id, role, rev from public.group_members',
  $$ values ('d5089821-ec6e-5ec3-a97c-3512e2c1324b'::uuid, 'a11a0000-0000-4000-8000-000000000001'::uuid,
    'owner', 1::bigint) $$,
  'whoever makes the group is its only member and the owner, with the id both sides compute'
);
select is(
  tests.write('save_group', jsonb_build_object('id', gen_random_uuid(), 'name', repeat('😀', 80),
    'type', type, 'default_currency', 'JPY', 'simplify_debts', true)),
  '{"status": "ok", "rev": 1}', 'a group of the type ' || type
)
from unnest(array['trip', 'home', 'couple', 'other']) as type;

-- What cannot be saved. Each payload is sent twice: for a new group and as a change of an existing one. -------

select throws_ok(
  format('select tests.write(%L, %L)', 'save_group', case target
    when 'a new group' then '{"id": "61000000-0000-4000-8000-000000000000", "name": "Home", "type": "home",
      "default_currency": "EUR"}'
    else '{"id": "60000000-0000-4000-8000-000000000003"}'
  end::jsonb || payload::jsonb),
  'PT422', 'invalid_payload', format('refused in %s: %s', target, what)
)
from (values
  ('{"name": null}', 'no name'),
  ('{"name": "  "}', 'a name of spaces'),
  ('{"name": "\u00a0Home"}', 'a no-break space before the name'),
  ('{"name": "Ho\nme"}', 'a name with a line break'),
  ('{"name": "Home\u202e"}', 'a name that turns the direction of the text'),
  (jsonb_build_object('name', repeat('x', 81))::text, 'a name of 81 characters'),
  ('{"name": 5}', 'a number as the name'),
  ('{"type": null}', 'no type'),
  ('{"type": "Trip"}', 'an unknown type'),
  ('{"type": "direct"}', 'the type of the hidden groups'),
  ('{"default_currency": null}', 'no currency'),
  ('{"default_currency": "eur"}', 'a currency in small letters'),
  ('{"default_currency": "XXX"}', 'a currency nobody can pay with'),
  ('{"default_currency": "EUR "}', 'a currency with a space'),
  ('{"default_currency": ["EUR"]}', 'a list as the currency'),
  ('{"simplify_debts": null}', 'neither yes nor no'),
  ('{"simplify_debts": "true"}', 'a text instead of yes or no'),
  ('{"created_by": "b0b00000-0000-4000-8000-000000000002"}', 'another author'),
  ('{"rev": 100}', 'a number'),
  ('{"deleted_at": null}', 'the time of the deletion')
) as bad (payload, what)
cross join unnest(array['a new group', 'a change']) as target;

select throws_ok(
  format('select tests.write(%L, %L)', 'save_group', '{"id": "61000000-0000-4000-8000-000000000000",
    "name": "Home", "type": "home", "default_currency": "EUR"}'::jsonb - key),
  'PT422', 'invalid_payload', format('refused in a new group: %s is missing', key)
)
from unnest(array['id', 'name', 'type', 'default_currency']) as key;
select throws_ok(
  format('select tests.write(%L, %L)', 'save_group',
    jsonb_build_object('id', id, 'name', 'Home', 'type', 'home', 'default_currency', 'EUR')),
  'PT422', 'invalid_payload', 'refused: an id that is ' || what
)
from (values
  (null::jsonb, 'null'),
  ('5', 'a number'),
  ('"home"', 'a word'),
  ('"60000000-0000-4000-8000-00000000000A"', 'in capitals'),
  ('"{60000000-0000-4000-8000-000000000003}"', 'in brackets'),
  ('"60000000-0000-4000-8000-000000000003\n"', 'followed by a line break')
) as bad (id, what);
select is(
  (select count(*) from public.groups), 5::bigint, 'nothing of all this was saved'
);

-- A change. -------------------------------------------------------------------------------------------

select is(
  tests.write('save_group', '{"id": "60000000-0000-4000-8000-000000000003",
    "simplify_debts": true}'),
  '{"status": "ok", "rev": 2}', 'a change raises the number by one'
);
select is(
  tests.group_of(:'trip') - array['id', 'created_by'],
  '{"name": "Lisbon Trip", "type": "trip", "rev": 2, "default_currency": "EUR", "simplify_debts": true}',
  'a missing key means unchanged'
);
reset role;
select tests.add_member(:'trip', :'ben');
update public.groups set updated_at = now() - interval '1 day' where id = :'trip';
select tests.login(:'ben');
select is(
  tests.write('save_group', '{"id": "60000000-0000-4000-8000-000000000003",
    "name": "Porto", "type": "other", "default_currency": "USD", "simplify_debts": false}'),
  '{"status": "ok", "rev": 4}', 'any member can change everything'
);
select is(
  tests.group_of(:'trip'),
  '{"id": "60000000-0000-4000-8000-000000000003", "name": "Porto", "type": "other", "rev": 4,
    "default_currency": "USD", "simplify_debts": false, "created_by": "a11a0000-0000-4000-8000-000000000001"}',
  'and Ana stays the one who made the group'
);
select is(
  (select updated_at from public.groups where id = :'trip'), now(), 'the time is that of the change'
);

-- Whose group it is. ------------------------------------------------------------------------------------

select tests.login(:'cleo');
select tests.refused('not_a_member', 'a stranger');
select throws_ok(
  $$ select tests.write('save_group', '{"id": "60000000-0000-4000-8000-000000000003", "name": "Mine",
    "type": "trip", "default_currency": "EUR"}') $$,
  'PT403', 'not_a_member', 'a stranger who tries to make a group with an id that is taken'
);
select throws_ok(
  $$ select tests.write('save_group', '{"id": "60000000-0000-4000-8000-000000000003", "name": 5}') $$,
  'PT403', 'not_a_member', 'the membership comes before the content'
);
select throws_ok(
  format($$ select tests.write('save_group', '{"id": "%s", "name": "Mine", "type": "trip",
    "default_currency": "EUR"}') $$, id),
  'PT403', 'not_a_member', 'refused for a new group: an id of ' || what
)
from (values
  ('4264b7ab-a6df-5ff4-8e14-f2f6648c01db', 'version 5, like that of the hidden group of Ana and Ben'),
  ('019b4d8e-7e1b-7000-8000-000000000000', 'version 7'),
  ('00000000-0000-0000-0000-000000000001', 'no version')
) as ids (id, what);
select throws_ok(
  $$ select tests.write('save_group_member', '{"group_id": "61000000-0000-4000-8000-000000000000",
    "id": "70000000-0000-4000-8000-000000000009", "placeholder_name": "Eve"}') $$,
  'PT403', 'not_a_member', 'a group that does not exist gives the same answer'
);

reset role;
update public.group_members set deleted_at = now(), left_name = 'Ben Roth' where user_id = :'ben';
select tests.login(:'ben');
select tests.refused('not_a_member', 'somebody who left');
reset role;
update public.group_members set deleted_at = null, left_name = null where user_id = :'ben';

update public.profiles set status = 'disabled' where id = :'ben';
select tests.login(:'ben');
select tests.refused('account_disabled', 'a disabled account');
reset role;
update public.profiles set status = 'active' where id = :'ben';

update public.groups set deleted_at = now() where id = :'trip';
select tests.login(:'ana');
select tests.refused('not_a_member', 'the owner of a deleted group');
reset role;
update public.groups set deleted_at = null where id = :'trip';

select tests.login_anon();
select throws_ok(
  format('select tests.write(%L, %L)', function, '{}'), '42501', 'permission denied for schema api',
  'somebody who is not signed in: ' || function
)
from unnest(array['save_group', 'save_group_member']) as function;

select tests.login(:'ana');
select is(tests.group_of(:'trip') -> 'rev', '4', 'none of this changed the number');

-- The hidden group of two friends. ------------------------------------------------------------------------

reset role;
insert into public.groups (id, type, default_currency, created_by, rev)
values ('4264b7ab-a6df-5ff4-8e14-f2f6648c01db', 'direct', 'EUR', :'ana', 0);
select tests.add_member('4264b7ab-a6df-5ff4-8e14-f2f6648c01db', :'ana');
select tests.login(:'ana');
select is(
  tests.write('save_group',
    '{"id": "4264b7ab-a6df-5ff4-8e14-f2f6648c01db", "default_currency": "INR"}'),
  '{"status": "ok", "rev": 2}', 'its currency can be changed'
);
select throws_ok(
  format('select tests.write(%L, %L)', function, payload), 'PT422', 'invalid_payload', 'but not ' || what
)
from (values
  ('save_group', '{"id": "4264b7ab-a6df-5ff4-8e14-f2f6648c01db", "name": "Us"}', 'its name'),
  ('save_group', '{"id": "4264b7ab-a6df-5ff4-8e14-f2f6648c01db", "type": "couple"}', 'its type'),
  ('save_group', '{"id": "4264b7ab-a6df-5ff4-8e14-f2f6648c01db", "simplify_debts": true}',
    'how debts are shown'),
  ('save_group_member', '{"group_id": "4264b7ab-a6df-5ff4-8e14-f2f6648c01db",
    "id": "70000000-0000-4000-8000-000000000009", "placeholder_name": "Eve"}', 'who is in it')
) as bad (function, payload, what);

-- Members without an account. -----------------------------------------------------------------------------

select is(
  tests.save_member('{"id": "70000000-0000-4000-8000-000000000001", "placeholder_name": " Tom "}'),
  '{"status": "ok", "rev": 5}', 'a placeholder is added'
);
select tests.login(:'ben');
select is(
  tests.save_member('{"id": "70000000-0000-4000-8000-000000000002", "placeholder_name": "Tom"}'),
  '{"status": "ok", "rev": 6}', 'another phone adds a second Tom: two people'
);
select is(
  tests.save_member('{"id": "70000000-0000-4000-8000-000000000001", "placeholder_name": "Tomás"}'),
  '{"status": "ok", "rev": 7}', 'any member can change the name'
);
select is(tests.names(), 'Tom 6, Tomás 7', 'each row has the number of its last change');
select is(tests.group_of(:'trip') -> 'rev', '7', 'and the group has the highest one');

-- He was removed, and a rename from a phone that was offline arrives.
reset role;
update public.group_members set deleted_at = now(), joined_at = now() - interval '9 days' where id = :'tom';
select tests.login(:'ana');
select is(
  tests.save_member('{"id": "70000000-0000-4000-8000-000000000001", "placeholder_name": "Tom B."}'),
  '{"status": "ok", "rev": 8}', 'saving somebody who was removed'
);
select results_eq(
  format('select placeholder_name, deleted_at, joined_at from public.group_members where id = %L', :'tom'),
  $$ values ('Tom B.', null::timestamptz, now()) $$,
  'adds them again, from now on'
);
reset role;
update public.group_members set joined_at = now() - interval '9 days' where id = :'tom';
select tests.login(:'ana');
select tests.save_member('{"id": "70000000-0000-4000-8000-000000000001", "placeholder_name": "Tom C."}');
select is(
  (select joined_at from public.group_members where id = :'tom'), now() - interval '9 days',
  'a rename does not change the day they joined'
);

-- What cannot be saved. ---------------------------------------------------------------------------------

select tests.write('save_group', '{"id": "61000000-0000-4000-8000-000000000000", "name": "Home",
  "type": "home", "default_currency": "EUR"}');
select tests.save_member('{"id": "70000000-0000-4000-8000-000000000003", "placeholder_name": "Eve"}', :'home');
select throws_ok(
  format('select tests.save_member(%L)', payload), 'PT422', 'invalid_payload', 'refused: ' || what
)
from (values
  ('{"placeholder_name": "Eve"}', 'no id'),
  ('{"id": "eve", "placeholder_name": "Eve"}', 'an id that is not one'),
  ('{"id": "70000000-0000-4000-8000-000000000009", "placeholder_name": "Eve", "group_id": null}', 'no group'),
  ('{"id": "70000000-0000-4000-8000-000000000009"}', 'neither an account nor a name'),
  ('{"id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a", "placeholder_name": "Ben",
    "user_id": "b0b00000-0000-4000-8000-000000000002"}', 'both'),
  ('{"id": "70000000-0000-4000-8000-000000000009", "placeholder_name": null}', 'null as the name'),
  ('{"id": "70000000-0000-4000-8000-000000000009", "placeholder_name": ""}', 'an empty name'),
  (jsonb_build_object('id', '70000000-0000-4000-8000-000000000009', 'placeholder_name', repeat('x', 51))::text,
    'a name of 51 characters'),
  ('{"id": "70000000-0000-4000-8000-000000000009", "placeholder_name": "E\u0007ve"}',
    'a name with a control character'),
  ('{"id": "70000000-0000-4000-8000-000000000009", "placeholder_name": "Eve", "role": "owner"}', 'a role'),
  ('{"id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a", "user_id": null}', 'null as the account'),
  ('{"id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a", "user_id": "ben"}', 'an account that is not an id'),
  ('{"id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a", "placeholder_name": "Benny"}', 'a name for a real person'),
  ('{"id": "70000000-0000-4000-8000-000000000001", "user_id": "b0b00000-0000-4000-8000-000000000002"}',
    'an account for a placeholder'),
  ('{"id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a", "user_id": "a11a0000-0000-4000-8000-000000000001"}',
    'the id of somebody else'),
  ('{"id": "11cd1c44-6d0c-5c5a-a5c0-0a3a7a5b0a11", "placeholder_name": "Eve"}',
    'an id that is not random for a placeholder'),
  ('{"id": "70000000-0000-4000-8000-000000000003", "placeholder_name": "Eve"}', 'a member of another group')
) as bad (payload, what);
select is(tests.names(), 'Tom 6, Tom C. 9', 'nothing of all this was saved');

-- Members with an account. ------------------------------------------------------------------------------

select is(
  tests.save_member('{"id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a",
    "user_id": "b0b00000-0000-4000-8000-000000000002"}'),
  '{"status": "ok", "rev": 3}', 'somebody who is in the group already: ok, with the number they have'
);
select is(tests.group_of(:'trip') -> 'rev', '9', 'nothing changes, also not the number of the group');
select throws_ok(
  format('select tests.save_member(%L)', jsonb_build_object(
    'id', extensions.uuid_generate_v5(:'trip', user_id), 'user_id', user_id)),
  'PT403', 'not_a_friend', 'refused: ' || what
)
from (values
  (:'cleo', 'somebody who is not a friend'),
  ('c1e00000-0000-4000-8000-000000000009', 'an account that does not exist, with the same answer')
) as people (user_id, what);
reset role;
update public.group_members set deleted_at = now(), left_name = 'Ben Roth' where user_id = :'ben';
select tests.login(:'ana');
select throws_ok(
  $$ select tests.save_member('{"id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a",
    "user_id": "b0b00000-0000-4000-8000-000000000002"}') $$,
  'PT403', 'not_a_friend', 'refused: somebody who left and is not a friend'
);

-- 100 people. -----------------------------------------------------------------------------------------------

-- Ana and two placeholders are there. Ben has left, and Zoe was removed.
reset role;
insert into public.group_members (id, group_id, placeholder_name, rev, deleted_at)
values ('70000000-0000-4000-8000-000000000005', :'trip', 'Zoe', 1, now());
insert into public.group_members (id, group_id, placeholder_name, rev)
select gen_random_uuid(), :'trip', 'Person ' || n, 1 from generate_series(1, 96) as n;
select tests.login(:'ana');
select is(
  tests.save_member('{"id": "70000000-0000-4000-8000-000000000006", "placeholder_name": "Number 100"}'),
  '{"status": "ok", "rev": 10}', 'a group can have 100 people, and those who left do not count'
);
select throws_ok(
  $$ select tests.save_member('{"id": "70000000-0000-4000-8000-000000000007", "placeholder_name": "Eve"}') $$,
  'PT409', 'group_full', 'but not 101'
);
select throws_ok(
  $$ select tests.save_member('{"id": "70000000-0000-4000-8000-000000000005", "placeholder_name": "Zoe"}') $$,
  'PT409', 'group_full', 'nobody keeps the place of somebody who left'
);
select is(
  tests.save_member('{"id": "70000000-0000-4000-8000-000000000006", "placeholder_name": "Last"}'),
  '{"status": "ok", "rev": 11}', 'a full group can still change a name'
);
select tests.write('remove_group_member', '{"group_id": "60000000-0000-4000-8000-000000000003",
  "id": "70000000-0000-4000-8000-000000000006"}');
select is(
  tests.save_member('{"id": "70000000-0000-4000-8000-000000000005", "placeholder_name": "Zoe"}'),
  '{"status": "ok", "rev": 13}', 'when somebody leaves, there is room for one more'
);

-- 500 rows, with everybody who has left. ----------------------------------------------------------------------

reset role;
insert into public.groups (id, name, type, default_currency, created_by)
values ('63000000-0000-4000-8000-000000000000', 'Club', 'other', 'EUR', :'ana');
select tests.add_member('63000000-0000-4000-8000-000000000000', :'ana');
insert into public.group_members (id, group_id, placeholder_name, rev, deleted_at)
select format('73000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid, '63000000-0000-4000-8000-000000000000',
  'Guest ' || n, 1, now()
from generate_series(1, 498) as n;
select tests.login(:'ana');
select is(
  tests.save_member('{"id": "73000000-0000-4000-8000-000000000499", "placeholder_name": "Guest 499"}',
    '63000000-0000-4000-8000-000000000000') ->> 'status',
  'ok', 'a group can have 500 people over time'
);
select throws_ok(
  $$ select tests.save_member('{"id": "73000000-0000-4000-8000-000000000500", "placeholder_name": "Guest 500"}',
    '63000000-0000-4000-8000-000000000000') $$,
  'PT409', 'group_full', 'but not 501, although only two of them are still there'
);
select is(
  tests.save_member(member, '63000000-0000-4000-8000-000000000000') ->> 'status', 'ok', 'it can still ' || what
)
from (values
  ('{"id": "73000000-0000-4000-8000-000000000001", "placeholder_name": "Guest 1"}'::jsonb,
    'take somebody back who left'),
  ('{"id": "73000000-0000-4000-8000-000000000499", "placeholder_name": "Zoe"}', 'change a name')
) as members (member, what);
reset role;
insert into public.friendships (user_id, friend_id, status, direct_group_id)
values (:'ana', :'cleo', 'accepted', '63000000-0000-4000-8000-000000000000');
select tests.login(:'ana');
select throws_ok(
  format('select tests.save_member(%L, %L)', jsonb_build_object('user_id', :'cleo',
    'id', extensions.uuid_generate_v5('63000000-0000-4000-8000-000000000000', :'cleo')),
    '63000000-0000-4000-8000-000000000000'),
  'PT409', 'group_full', 'a friend cannot be added either'
);
select is(
  (select count(*) from public.group_members where group_id = '63000000-0000-4000-8000-000000000000'), 500::bigint,
  'so the list of a group has an end'
);

-- 500 groups. ---------------------------------------------------------------------------------------------------

reset role;
select tests.create_user('gil@example.com', 'Gil') as gil \gset
select tests.join_groups(:'gil', 499, 'trip'), tests.join_groups(:'gil', 5, 'direct');
create function tests.new_group(p_id uuid) returns text language sql
as $$
  select tests.write('save_group', jsonb_build_object('id', p_id, 'name', 'New', 'type', 'home',
    'default_currency', 'EUR')) ->> 'status'
$$;
grant execute on function tests.new_group(uuid) to authenticated;
select tests.login(:'gil');
select is(
  tests.new_group('64000000-0000-4000-8000-000000000001'), 'ok',
  'somebody can be in 500 groups, and the hidden ones do not count'
);
select throws_ok(
  $$ select tests.new_group('64000000-0000-4000-8000-000000000002') $$, 'PT409', 'too_many_groups', 'but not in 501'
);
select is(
  (select count(*) from public.groups where id = '64000000-0000-4000-8000-000000000002'), 0::bigint,
  'the group is not saved'
);
select is(tests.new_group('64000000-0000-4000-8000-000000000001'), 'ok', 'saving one that is there is still fine');
select tests.write('delete_group', '{"group_id": "64000000-0000-4000-8000-000000000001"}');
select is(
  tests.new_group('64000000-0000-4000-8000-000000000002'), 'ok', 'when one is deleted, there is room for another one'
);
select tests.login(:'ana');

-- Repeated, late and crossed requests. ----------------------------------------------------------------------

select tests.write('save_group', '{"id": "61000000-0000-4000-8000-000000000000", "name": "First"}',
  p_op => '0b000000-0000-4000-8000-000000000001', p_seq => 1000) as answer \gset
select is(
  tests.write('save_group', '{"id": "61000000-0000-4000-8000-000000000000", "name": "Second"}',
    p_op => '0b000000-0000-4000-8000-000000000001', p_seq => 1001),
  :'answer'::jsonb, 'a repeated request gets the first answer'
);
select is(tests.group_of(:'home') ->> 'name', 'First', 'and changes nothing');
select is(
  tests.write('save_group', '{"id": "61000000-0000-4000-8000-000000000000", "name": "Late"}',
    p_seq => 999),
  '{"status": "stale", "rev": 3}', 'a late request gets the number the group has now'
);
select is(
  tests.write('save_group_member', '{"group_id": "61000000-0000-4000-8000-000000000000",
    "id": "70000000-0000-4000-8000-000000000003", "placeholder_name": "Late"}', p_seq => 1),
  '{"status": "stale", "rev": 2}', 'a late member gets the number of their row'
);
select is(
  tests.write('save_group', '{"id": "61000000-0000-4000-8000-000000000000", "name": "Laptop"}',
    p_seq => 1, p_device => 'de000000-0000-4000-8000-000000000011'),
  '{"status": "ok", "rev": 4}', 'another device has its own numbers, and the last request to arrive wins'
);
-- The answer to a new group got lost, and the app sends it again as a new request.
select is(
  tests.write('save_group', '{"id": "61000000-0000-4000-8000-000000000000", "name": "Home",
    "type": "home", "default_currency": "CHF", "simplify_debts": false}', p_seq => 1002),
  '{"status": "ok", "rev": 5}', 'a group that is there already is changed'
);
select is(
  (select count(*) from public.group_members where group_id = :'home' and role = 'owner'), 1::bigint,
  'and still has one owner'
);

-- An error undoes everything, so the same request works later.
select throws_ok(
  $$ select tests.write('save_group', '{"id": "61000000-0000-4000-8000-000000000000", "name": 5}',
    p_op => '0b000000-0000-4000-8000-000000000002', p_seq => 5000) $$,
  'PT422', 'invalid_payload', 'a refused request'
);
select is(
  tests.write('save_group', '{"id": "61000000-0000-4000-8000-000000000000", "name": "Home"}',
    p_op => '0b000000-0000-4000-8000-000000000002', p_seq => 1003),
  '{"status": "ok", "rev": 6}', 'leaves neither its id nor its number behind'
);

select * from finish();
rollback;
