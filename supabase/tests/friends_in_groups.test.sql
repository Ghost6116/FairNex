-- Friends as members of a group: save_group_member with an account. Placeholders are in group_writes.test.sql.
begin;
\ir support/helpers.psql
select plan(49);

select tests.create_user('ana@example.com', 'Ana Silva', 'a11a0000-0000-4000-8000-000000000001') as ana \gset
select tests.create_user('ben@example.com', 'Ben Roth', 'b0b00000-0000-4000-8000-000000000002') as ben \gset
select tests.create_user('cleo@example.com', 'Cleo Marin', 'c1e00000-0000-4000-8000-000000000009') as cleo \gset
select tests.create_user('dan@example.com', 'Dan', 'da000000-0000-4000-8000-000000000004') as dan \gset
\set trip 60000000-0000-4000-8000-000000000003
\set home 61000000-0000-4000-8000-000000000000
\set pair 4264b7ab-a6df-5ff4-8e14-f2f6648c01db

create function tests.add(p_user_id uuid, p_group_id uuid default '60000000-0000-4000-8000-000000000003')
returns jsonb language sql
as $$
  select tests.write('save_group_member', jsonb_build_object('group_id', p_group_id,
    'id', extensions.uuid_generate_v5(p_group_id, p_user_id::text), 'user_id', p_user_id))
$$;
create function tests.request(p_from uuid, p_email text) returns uuid language sql security definer
as $$ select id from public.friendships where user_id = p_from and invited_email = p_email $$;
-- One person as the signed-in user gets them.
create function tests.member(p_user_id uuid, p_group_id uuid default '60000000-0000-4000-8000-000000000003')
returns text language sql
as $$
  select concat_ws(' ', m ->> 'name', m ->> 'role', m ->> 'rev',
    case when m ->> 'deleted_at' is not null then 'left' end)
  from jsonb_array_elements(api.sync_group(p_group_id) -> 'members') as m
  where m ->> 'user_id' = p_user_id::text
$$;
grant execute on all functions in schema tests to authenticated;

select tests.login(:'ana');
select tests.write('save_group', jsonb_build_object('id', id, 'name', name, 'type', 'trip', 'default_currency', 'EUR'))
from (values (:'trip', 'Lisbon Trip'), (:'home', 'Home')) as groups (id, name);

-- Only an accepted friend of the caller. ----------------------------------------------------------------

select throws_ok(
  format('select tests.add(%L)', :'ben'), 'PT403', 'not_a_friend', 'refused: a stranger'
);
select tests.write('request_friend', '{"email": "ben@example.com"}');
select throws_ok(
  format('select tests.add(%L)', :'ben'), 'PT403', 'not_a_friend', 'refused: somebody who has not answered yet'
);
select tests.login(:'ben');
select tests.write('answer_friend_request',
  jsonb_build_object('id', tests.request(:'ana', 'ben@example.com'), 'accept', false));
select tests.login(:'ana');
select throws_ok(
  format('select tests.add(%L)', :'ben'), 'PT403', 'not_a_friend', 'refused: somebody who declined, the same answer'
);
select tests.login(:'ben');
select tests.write('answer_friend_request',
  jsonb_build_object('id', tests.request(:'ana', 'ben@example.com'), 'accept', true));
select tests.login(:'ana');
select is(tests.add(:'ben'), '{"status": "ok", "rev": 2}', 'a friend is added');
select is(tests.member(:'ben'), 'Ben Roth member 2', 'as a member');
select is(api.sync_group(:'trip') #> '{group,rev}', '2', 'with the new number of the group');
select is(tests.add(:'ben'), '{"status": "ok", "rev": 2}', 'a second time changes nothing');
select tests.login(:'ben');
select is(tests.member(:'ana'), 'Ana Silva owner 1', 'he sees the group at once');

-- Ben asked nobody, but he is a friend too, so he can add Ana. Dan is no friend of either.
select tests.write('save_group', '{"id": "62000000-0000-4000-8000-000000000000", "name": "Ben''s", "type": "home",
  "default_currency": "EUR"}');
select is(
  tests.add(:'ana', '62000000-0000-4000-8000-000000000000') ->> 'status', 'ok',
  'it does not matter which of the two asked'
);

-- Cleo is a friend of Ben and not of Ana.
select tests.write('request_friend', '{"email": "cleo@example.com"}');
select tests.login(:'cleo');
select tests.write('answer_friend_request',
  jsonb_build_object('id', tests.request(:'ben', 'cleo@example.com'), 'accept', true));
select tests.login(:'ana');
select throws_ok(
  format('select tests.add(%L)', :'cleo'), 'PT403', 'not_a_friend', 'refused: the friend of a friend'
);
select tests.login(:'ben');
select is(tests.add(:'cleo'), '{"status": "ok", "rev": 3}', 'any member can add their own friends');
select tests.login(:'ana');
select is(
  tests.add(:'cleo'), '{"status": "ok", "rev": 3}',
  'the same person from the phone of somebody who is no friend: ok, because they are there already'
);
select tests.login(:'dan');
select throws_ok(
  format('select tests.add(%L)', :'dan'), 'PT403', 'not_a_member', 'nobody can add themselves'
);
select tests.login(:'cleo');
select throws_ok(
  format('select tests.add(%L, %L)', :'ben', :'home'), 'PT403', 'not_a_member', 'nor a friend to a group of others'
);

-- What cannot be saved for a real person.
select tests.login(:'ana');
select throws_ok(
  format('select tests.write(%L, %L)', 'save_group_member', jsonb_build_object('group_id', :'home',
    'id', extensions.uuid_generate_v5(:'home', :'ben'), 'user_id', :'ben') || payload),
  'PT422', 'invalid_payload', 'refused: ' || what
)
from (values
  ('{"id": "70000000-0000-4000-8000-000000000001"}'::jsonb, 'a random id'),
  (jsonb_build_object('id', extensions.uuid_generate_v5(:'trip', :'ben')), 'the id from another group'),
  (jsonb_build_object('id', extensions.uuid_generate_v5(:'home', :'cleo')), 'the id of somebody else'),
  ('{"role": "owner"}', 'a role'),
  ('{"placeholder_name": "Ben"}', 'a name'),
  ('{"user_id": null}', 'null as the account'),
  (jsonb_build_object('user_id', upper(:'ben')), 'capitals in the account')
) as bad (payload, what);
select throws_ok(
  format('select tests.add(%L, %L)', :'ben', :'pair'), 'PT422', 'invalid_payload',
  'refused: anything about the hidden group'
);

-- Leaving and coming back. --------------------------------------------------------------------------------

select tests.login(:'ben');
select tests.write('remove_group_member',
  jsonb_build_object('group_id', :'trip', 'id', extensions.uuid_generate_v5(:'trip', :'ben')));
select tests.write('save_profile', '{"display_name": "Benjamin"}');
reset role;
update public.group_members set joined_at = now() - interval '9 days' where user_id = :'ben';
select tests.login(:'cleo');
select is(tests.member(:'ben'), 'Ben Roth member 4 left', 'Ben has left');
select is(tests.add(:'ben'), '{"status": "ok", "rev": 5}', 'a friend adds him again');
select is(tests.member(:'ben'), 'Benjamin member 5', 'it is the same row, with the name he has now');
reset role;
select results_eq(
  format('select left_name, joined_at, deleted_at from public.group_members where group_id = %L and user_id = %L',
    :'trip', :'ben'),
  $$ values (null::text, now(), null::timestamptz) $$, 'he joined today, and the old name is erased'
);

-- When the friendship has ended, nobody can bring him back. While he is there, nothing changes.
select tests.login(:'ana');
select tests.write('remove_friend', f - array['user_id', 'name', 'avatar_path', 'direct_group_id'])
from jsonb_array_elements(api.sync_overview() -> 'friends') as f where f ->> 'user_id' = :'ben';
select is(tests.member(:'ben'), 'Benjamin member 5', 'the end of a friendship does not touch other groups');
select is(tests.add(:'ben') ->> 'status', 'ok', 'saving him again is still fine');
select tests.login(:'ben');
select tests.write('remove_group_member',
  jsonb_build_object('group_id', :'trip', 'id', extensions.uuid_generate_v5(:'trip', :'ben')));
select tests.login(:'ana');
select throws_ok(
  format('select tests.add(%L)', :'ben'), 'PT403', 'not_a_friend',
  'refused: somebody who left and is no friend any more'
);
select is(tests.member(:'ben'), 'Benjamin member 6 left', 'nothing changed');

-- 100 people. ---------------------------------------------------------------------------------------------

reset role;
insert into public.group_members (id, group_id, placeholder_name, rev)
select gen_random_uuid(), :'trip', 'Person ' || n, 1
from generate_series(1, 100 - (select count(*)::int from public.group_members
  where group_id = :'trip' and deleted_at is null)) as n;
select tests.login(:'dan');
select tests.write('request_friend', '{"email": "cleo@example.com"}');
select tests.login(:'cleo');
select throws_ok(
  format('select tests.add(%L)', :'dan'), 'PT403', 'not_a_friend', 'in a full group, no friend is the first answer'
);
select tests.write('answer_friend_request',
  jsonb_build_object('id', tests.request(:'dan', 'cleo@example.com'), 'accept', true));
select throws_ok(
  format('select tests.add(%L)', :'dan'), 'PT409', 'group_full', 'for a friend it is that there is no room'
);
select throws_ok(
  format('select tests.add(%L)', :'ben'), 'PT409', 'group_full', 'nor for a friend who left and wants to come back'
);
-- Somebody has filled the group with invented people, and the owner removes them.
reset role;
update public.group_members set deleted_at = now() where group_id = :'trip' and placeholder_name like 'Person %';
select tests.login(:'cleo');
select is(tests.add(:'ben') ->> 'status', 'ok', 'as soon as others have left, he can');

-- An account that is deleted or disabled. -------------------------------------------------------------------

reset role;
update public.profiles set status = 'disabled' where id = :'dan';
select tests.login(:'cleo');
select is(tests.add(:'dan') ->> 'status', 'ok', 'nothing tells that the account of a friend is disabled');
select tests.write('save_group', '{"id": "63000000-0000-4000-8000-000000000000", "name": "New", "type": "home",
  "default_currency": "EUR"}');
reset role;
delete from auth.users where id = :'dan';
select tests.login(:'cleo');
select throws_ok(
  format('select tests.add(%L, %L)', :'dan', '63000000-0000-4000-8000-000000000000'), 'PT403', 'not_a_friend',
  'refused: a deleted account'
);

-- How many groups somebody can be in, and how many people somebody can add. ----------------------------------

reset role;
select tests.create_user('eve@example.com', 'Eve') as eve \gset
select tests.create_user('fay@example.com', 'Fay') as fay \gset
select tests.create_user('gus@example.com', 'Gus') as gus \gset
\set one 64000000-0000-4000-8000-000000000001
\set two 64000000-0000-4000-8000-000000000002
insert into public.friendships (user_id, friend_id, status, direct_group_id)
values (:'eve', :'fay', 'accepted', :'pair'), (:'eve', :'gus', 'accepted', :'pair');
select tests.join_groups(:'fay', 399, 'trip'), tests.join_groups(:'fay', 5, 'direct'),
  tests.join_groups(:'fay', 1, 'home'), tests.join_groups(:'fay', 1, 'couple');
-- One of them is deleted, and she has left another one.
update public.groups set deleted_at = now()
where type = 'home' and id in (select group_id from public.group_members where user_id = :'fay');
update public.group_members set deleted_at = now()
where user_id = :'fay' and group_id in (select id from public.groups where type = 'couple');

select tests.login(:'eve');
select tests.write('save_group',
  jsonb_build_object('id', id, 'name', 'Eve''s', 'type', 'trip', 'default_currency', 'EUR'))
from unnest(array[:'one', :'two']) as id;
select is(
  tests.add(:'fay', :'one') ->> 'status', 'ok',
  'somebody can be added up to 400 groups. Hidden, deleted and former groups do not count'
);
select throws_ok(
  format('select tests.add(%L, %L)', :'fay', :'two'), 'PT409', 'too_many_groups', 'but not to number 401'
);
select is(jsonb_array_length(api.sync_group(:'two') -> 'members'), 1, 'and nothing of it is saved');
select is(tests.add(:'fay', :'one') ->> 'status', 'ok', 'saving her where she is already is fine');
select tests.login(:'fay');
select is(
  tests.write('save_group', '{"id": "64000000-0000-4000-8000-000000000003", "name": "Fay''s", "type": "home",
    "default_currency": "EUR"}') ->> 'status',
  'ok', 'she can still make groups of her own: others cannot use up all her places'
);
select tests.write('remove_group_member',
  jsonb_build_object('group_id', id, 'id', extensions.uuid_generate_v5(id, :'fay')))
from unnest(array[:'one', '64000000-0000-4000-8000-000000000003']::uuid[]) as id;
select tests.login(:'eve');
select is(tests.add(:'fay', :'two') ->> 'status', 'ok', 'when she has left one, there is room for another one');
select throws_ok(
  format('select tests.add(%L, %L)', :'fay', :'one'), 'PT409', 'too_many_groups',
  'coming back needs a place too'
);

reset role;
select is(
  (select people_added from private.daily_writes where user_id = :'eve'), 2,
  'only people who were really added count for the day'
);
update private.daily_writes set people_added = 99 where user_id = :'eve';
select tests.login(:'eve');
select is(tests.add(:'gus', :'one') ->> 'status', 'ok', 'person 100 of a day is fine');
select is(tests.add(:'gus', :'one') ->> 'status', 'ok', 'the same one again does not count');
select throws_ok(
  format('select tests.add(%L, %L)', :'gus', :'two'), 'PT429', 'daily_limit', 'person 101 is refused'
);
select is(
  tests.write('save_group_member', jsonb_build_object('group_id', :'two',
    'id', '74000000-0000-4000-8000-000000000001', 'placeholder_name', 'Tom')) ->> 'status',
  'ok', 'a placeholder is nobody whom it could bother, so it does not count'
);
select tests.login(:'gus');
select tests.write('remove_group_member',
  jsonb_build_object('group_id', :'one', 'id', extensions.uuid_generate_v5(:'one', :'gus')));
select tests.login(:'eve');
select throws_ok(
  format('select tests.add(%L, %L)', :'gus', :'one'), 'PT429', 'daily_limit',
  'adding somebody again who has just left counts too'
);

select * from finish();
rollback;
