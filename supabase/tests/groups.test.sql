-- Who can see a group and its members, what their names look like, and what happens to groups when an account
-- is deleted. The ids of Ana, Ben and their group are those of the worked example in docs/SYNC_CONTRACT.md.
begin;
\ir support/helpers.psql
select plan(61);

select tests.create_user('ana@example.com', 'Ana Silva', 'a11a0000-0000-4000-8000-000000000001') as ana \gset
select tests.create_user('ben@example.com', 'Ben Roth', 'b0b00000-0000-4000-8000-000000000002') as ben \gset
select tests.create_user('cleo@example.com', 'Cleo Marin') as cleo \gset
select tests.create_user('dan@example.com', 'Dan') as dan \gset
\set trip 60000000-0000-4000-8000-000000000003
\set tom 70000000-0000-4000-8000-000000000001

-- The members of a group as the signed-in user gets them.
create function tests.members(p_group_id uuid) returns table (name text, role text, rev bigint, gone boolean)
language sql
as $$
  select m ->> 'name', m ->> 'role', (m -> 'rev')::bigint, m ->> 'deleted_at' is not null
  from jsonb_array_elements(api.sync_group(p_group_id) -> 'members') as m
$$;
-- What this user can read of groups. An empty line for somebody who sees nothing.
create function tests.visible() returns text
language sql
as $$
  select concat_ws(', ',
    (select 'groups' from public.groups limit 1),
    (select 'group_members' from public.group_members limit 1),
    (select 'sync_group' where api.sync_group('60000000-0000-4000-8000-000000000003') is not null),
    (select 'members_with_names'
      where private.members_with_names('60000000-0000-4000-8000-000000000003') is not null),
    (select 'sync_overview' where api.sync_overview() -> 'groups' <> '[]')
  )
$$;
grant execute on function tests.members(uuid), tests.visible() to authenticated;

-- The currencies. -------------------------------------------------------------------------------------

select is((select count(*) from private.currencies), 155::bigint, '155 currencies');
select is_empty(
  $$ select code from private.currencies where code !~ '^[A-Z]{3}$' $$, 'all of them have three letters'
);

-- Members of a group. ---------------------------------------------------------------------------------

select tests.login(:'ana');
select is(
  tests.write('save_group', '{"id": "60000000-0000-4000-8000-000000000003", "name": "Lisbon Trip",
    "type": "trip", "default_currency": "EUR", "simplify_debts": false}'),
  '{"status": "ok", "rev": 1}', 'Ana creates a group'
);
reset role;
select is(
  tests.add_member(:'trip', :'ben'), '3cd922ad-efeb-5cb7-ab1e-266b5834763a'::uuid,
  'the id of a member is the UUID version 5 of the group and the user'
);
update public.profiles set avatar_path = 'ben.jpg' where id = :'ben';

select tests.login(:'ben');
select is(
  api.sync_group(:'trip') #- '{group,created_at}' #- '{group,updated_at}',
  '{
    "group": {
      "id": "60000000-0000-4000-8000-000000000003", "name": "Lisbon Trip", "type": "trip",
      "default_currency": "EUR", "simplify_debts": false,
      "created_by": "a11a0000-0000-4000-8000-000000000001", "rev": 2
    },
    "members": [
      {"id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a", "user_id": "b0b00000-0000-4000-8000-000000000002",
        "name": "Ben Roth", "avatar_path": "ben.jpg", "role": "member", "rev": 2, "deleted_at": null},
      {"id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "user_id": "a11a0000-0000-4000-8000-000000000001",
        "name": "Ana Silva", "avatar_path": null, "role": "owner", "rev": 1, "deleted_at": null}
    ],
    "expenses": [], "settlements": [], "next_after": 2, "has_more": false
  }',
  'Ben gets the group with the names and pictures of all, sorted by id, and nothing else'
);
select ok(
  (api.sync_group(:'trip') #>> '{group,created_at}')::timestamptz = now()
    and (api.sync_group(:'trip') #>> '{group,updated_at}')::timestamptz = now(),
  'and the times'
);
select is(
  api.sync_group(:'trip', null, null) - 'group', api.sync_group(:'trip') - 'group',
  'null as the number and the limit is fine'
);
select is(
  api.sync_overview() - array['epoch', 'me'],
  '{"groups": [{"id": "60000000-0000-4000-8000-000000000003", "rev": 2}],
    "friends": [], "outgoing_requests": [], "incoming_requests": []}',
  'the overview lists the group with its number'
);
select results_eq(
  'select name, rev from public.groups', $$ values ('Lisbon Trip', 2::bigint) $$,
  'Ben can read the table of groups'
);
select is(
  (select count(*) from public.group_members), 2::bigint, 'and the members of his group'
);
select is_empty(
  format('select from public.profiles where id = %L', :'ana'), 'but not the profile of Ana'
);

-- Nobody writes directly, not even the owner. -----------------------------------------------------------

select tests.login(:'ana');
select throws_ok(
  statement, '42501', 'permission denied for table ' || split_part(split_part(statement, 'public.', 2), ' ', 1),
  'refused: ' || what
)
from (values
  ($$ insert into public.groups (id, name, type, default_currency, created_by)
      values (gen_random_uuid(), 'Home', 'home', 'EUR', auth.uid()) $$, 'adding a group'),
  ($$ update public.groups set name = 'Home' $$, 'changing a group'),
  ('delete from public.groups', 'deleting a group'),
  ($$ insert into public.group_members (id, group_id, placeholder_name, rev)
      select gen_random_uuid(), id, 'Eve', 1 from public.groups $$, 'adding a member'),
  ($$ update public.group_members set role = 'owner' $$, 'changing a member'),
  ('delete from public.group_members', 'deleting a member')
) as direct (statement, what);
select throws_ok(
  'select from private.currencies', '42501', null, 'the list of currencies is private'
);

-- The steps of a write do not check who is asking, so nobody may call them alone.
select throws_ok(
  format('select private.%s', step), '42501', null, 'cannot be called alone: ' || step
)
from unnest(array[
  'lock_group(gen_random_uuid())', 'next_rev(gen_random_uuid())', 'pass_on_group(gen_random_uuid(), 1)'
]) as step;

-- Everybody else sees nothing. --------------------------------------------------------------------------

\set all 'groups, group_members, sync_group, members_with_names, sync_overview'

select is(tests.visible(), :'all', 'a member sees the group in every place');
select tests.login(:'cleo');
select is(tests.visible(), '', 'a stranger sees nothing');
select is(api.sync_group(gen_random_uuid()), null, 'a group that does not exist gives the same answer');
select is(api.sync_group(null), null, 'so does no group');

-- Somebody who left, before and after.
reset role;
select private.next_rev(:'trip') as rev \gset
update public.group_members set deleted_at = now(), left_name = 'Ben Roth', rev = :rev where user_id = :'ben';
select tests.login(:'ben');
select is(tests.visible(), '', 'somebody who left sees nothing');
select tests.write('save_profile', '{"display_name": "Benjamin"}');
select tests.login(:'ana');
select results_eq(
  format('select * from tests.members(%L)', :'trip'),
  $$ values ('Ben Roth', 'member', 3::bigint, true), ('Ana Silva', 'owner', 1, false) $$,
  'the others see the name of the day he left'
);
select is(
  api.sync_group(:'trip') #> '{members,0,avatar_path}', 'null', 'and no picture'
);
select is(api.sync_group(:'trip') #> '{group,rev}', '3', 'his new name does not change the group');

reset role;
update public.group_members set deleted_at = null, left_name = null where user_id = :'ben';
select tests.login(:'ben');
select is(tests.visible(), :'all', 'somebody who is back sees everything again');

-- A token stays valid after the account was disabled.
reset role;
update public.profiles set status = 'disabled' where id = :'ben';
select tests.login(:'ben');
select is(tests.visible(), '', 'a disabled account sees nothing');
select is(api.sync_overview() #>> '{me,status}', 'disabled', 'only why');
select tests.login(:'ana');
select is(
  api.sync_group(:'trip') #>> '{members,0,name}', 'Benjamin',
  'for the others, nothing changes: the account can come back'
);
reset role;
update public.profiles set status = 'active' where id = :'ben';

update public.groups set deleted_at = now() where id = :'trip';
select tests.login(:'ana');
select is(tests.visible(), '', 'nobody sees a deleted group, not even its owner');
reset role;
update public.groups set deleted_at = null where id = :'trip';

select tests.login_anon();
select throws_ok(statement, '42501', null, 'not signed in: ' || statement)
from (values
  ('select from public.groups'),
  ('select from public.group_members'),
  ('select api.sync_group(gen_random_uuid())')
) as reads (statement);
reset role;

-- The rules of the tables, for every later function that writes them. -----------------------------------

insert into public.groups (id, type, default_currency, created_by)
values (private.member_id(:'ana', :'ben'), 'direct', 'EUR', :'ana');
select throws_ok(
  format('update public.groups set %s where id = %L', change, :'trip'), state, null, 'refused: a group ' || what
)
from (values
  ('name = null', '23514', 'without a name'),
  ($$ type = 'direct' $$, '23514', 'of two friends with a name'),
  ($$ name = ' Home' $$, '23514', 'with a space before its name'),
  ($$ default_currency = 'XXX' $$, '23503', 'with an unknown currency')
) as bad (change, state, what);
select throws_ok(
  format($$ update public.group_members set %s where id = '3cd922ad-efeb-5cb7-ab1e-266b5834763a' $$, change),
  state, null, 'refused: a member ' || what
)
from (values
  ($$ placeholder_name = 'Ben' $$, '23514', 'with an account and a name of their own'),
  ('user_id = null', '23514', 'without an account and a name'),
  ($$ role = 'owner' $$, '23505', 'who is the second owner'),
  ($$ left_name = 'Ben' $$, '23514', 'who is there and has the name of the day they left')
) as bad (change, state, what);
select throws_ok(
  $$ update public.group_members set deleted_at = now() where role = 'owner' $$, '23514', null,
  'refused: an owner who left'
);

-- A new name reaches the groups. ------------------------------------------------------------------------

-- A second group, in which Ben is active, and a third one that he left.
insert into public.groups (id, name, type, default_currency, created_by, rev)
values ('61000000-0000-4000-8000-000000000000', 'Home', 'home', 'EUR', :'cleo', 10),
  ('62000000-0000-4000-8000-000000000000', 'Old', 'other', 'EUR', :'cleo', 20);
select tests.add_member('61000000-0000-4000-8000-000000000000', :'ben');
select tests.add_member('62000000-0000-4000-8000-000000000000', :'ben');
update public.group_members set deleted_at = now(), left_name = 'Benjamin'
where group_id = '62000000-0000-4000-8000-000000000000';

-- Ben has a friend and an open request. Cleo and Dan are friends.
insert into public.friendships (user_id, friend_id, invited_email, status, direct_group_id)
values (:'cleo', :'ben', null, 'accepted', private.member_id(:'ana', :'ben')),
  (:'ben', null, 'eve@example.com', 'pending', null),
  (:'cleo', :'dan', null, 'accepted', private.member_id(:'ana', :'ben'));
-- The friendships that this transaction holds, by the names of the two.
create function tests.held() returns text language sql
as $$
  select string_agg(concat_ws(' ', p.display_name, coalesce(friend.display_name, invited_email)), ', '
    order by p.display_name)
  from public.friendships f
  join public.profiles p on p.id = f.user_id
  left join public.profiles friend on friend.id = f.friend_id
  where f.xmax::text = (txid_current() % 4294967296)::text
$$;
create function tests.writes_today() returns int language sql
as $$ select writes from private.daily_writes where user_id = 'b0b00000-0000-4000-8000-000000000002' $$;
select tests.writes_today() as before \gset

create temp view numbers as
select g.name, g.rev as group_rev, m.rev as member_rev
from public.groups g join public.group_members m on m.group_id = g.id
where m.user_id = 'b0b00000-0000-4000-8000-000000000002';

select tests.login(:'ben');
select is(
  tests.write('save_profile', '{"display_name": "Ben Roth", "locale": "de"}'), '{"status": "ok", "rev": null}',
  'Ben changes his name'
);
reset role;
select set_eq(
  'select * from numbers',
  $$ values ('Lisbon Trip', 4::bigint, 4::bigint), ('Home', 12, 12), ('Old', 21, 21) $$,
  'every group in which he is active gets a new number, and so does he'
);
select is(tests.writes_today() - :before, 3, 'a new name counts as one write, and as one more for each of these groups');
select is(
  tests.held(), 'Ben Roth eve@example.com, Cleo Marin Ben Roth',
  'his friendships and requests are locked. So a friend who adds him just now has to wait and gets the new name'
);
select tests.login(:'ben');
select tests.write('save_profile', '{"display_name": " Ben Roth ", "default_currency": "USD", "locale": null}');
reset role;
select set_eq(
  'select * from numbers',
  $$ values ('Lisbon Trip', 4::bigint, 4::bigint), ('Home', 12, 12), ('Old', 21, 21) $$,
  'the same name again and other changes do not'
);
select is(tests.writes_today() - :before, 4, 'so they count as one write');

-- Somebody in very many groups. More than 200 of them do not count, so nobody has too many for a new name.
create function tests.join_groups(p_from int, p_to int) returns void language sql
as $$
  insert into public.groups (id, name, type, default_currency, created_by)
  select format('65000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid, 'G', 'other', 'EUR',
    'c1e00000-0000-4000-8000-000000000009'
  from generate_series(p_from, p_to) as n;
  insert into public.group_members (id, group_id, user_id, role, rev)
  select private.member_id(id, created_by), id, created_by, 'owner', 1
  from public.groups where name = 'G' on conflict do nothing;
$$;
select tests.create_user('gil@example.com', 'Gil', 'c1e00000-0000-4000-8000-000000000009') as gil \gset
create function tests.rename(p_writes int, p_name text) returns text language plpgsql
as $$
begin
  perform set_config('role', 'none', true);
  insert into private.daily_writes (user_id, day, writes)
  values ('c1e00000-0000-4000-8000-000000000009', (now() at time zone 'utc')::date, p_writes)
  on conflict (user_id, day) do update set writes = excluded.writes;
  perform tests.login('c1e00000-0000-4000-8000-000000000009');
  perform tests.write('save_profile', jsonb_build_object('display_name', p_name));
  perform set_config('role', 'none', true);
  return (select writes from private.daily_writes where user_id = 'c1e00000-0000-4000-8000-000000000009');
end
$$;
select tests.join_groups(1, 199);
select is(tests.rename(1800, 'Gil A'), '2000', 'in 199 groups a new name counts as 200');
select throws_ok($$ select tests.rename(1801, 'Gil B') $$, 'PT429', 'daily_limit', 'and is refused when fewer are left');
select tests.join_groups(200, 230);
select is(tests.rename(0, 'Gil B'), '201', 'in 230 groups it counts as 201');
select results_eq(
  $$ select count(*), min(rev), max(rev) from public.groups where name = 'G' and rev > 1 $$,
  'values (230::bigint, 2::bigint, 3::bigint)', 'but reaches all of them'
);
select throws_ok($$ select tests.rename(1800, 'Gil C') $$, 'PT429', 'daily_limit', 'refused when fewer than 201 are left');

-- A deleted account. ------------------------------------------------------------------------------------

-- Ana owns the trip. Dan came first, but his account is deleted already. Then came Cleo, then Ben.
select tests.add_member(:'trip', :'cleo');
select tests.add_member(:'trip', :'dan');
update public.group_members set joined_at = now() - days * interval '1 day'
from (values (:'dan'::uuid, 9), (:'cleo', 5), (:'ben', 4)) as joined (who, days)
where group_id = :'trip' and user_id = who;
insert into public.group_members (id, group_id, placeholder_name, rev, joined_at)
values (:'tom', :'trip', 'Tom', private.next_rev(:'trip'), now() - interval '20 days');
delete from auth.users where id = :'dan';
select tests.login(:'cleo');
select set_eq(
  format('select * from tests.members(%L)', :'trip'),
  $$ values ('Ana Silva', 'owner', 1::bigint, false), ('Ben Roth', 'member', 4, false),
    ('Cleo Marin', 'member', 5, false), ('Tom', 'member', 7, false), (null, 'member', 8, false) $$,
  'a deleted account stays a member without a name, so that the others can settle up'
);

-- An owner. She left another group before.
reset role;
insert into public.group_members (id, group_id, user_id, rev, deleted_at, left_name)
select private.member_id(id, :'ana'), id, :'ana', 1, now(), 'Ana' from public.groups where name = 'Old';
-- And one is hers alone, except for a placeholder.
insert into public.groups (id, name, type, default_currency, created_by)
values ('63000000-0000-4000-8000-000000000000', 'Ana and Tom', 'other', 'EUR', :'ana');
insert into public.group_members (id, group_id, user_id, placeholder_name, role, rev)
values (gen_random_uuid(), '63000000-0000-4000-8000-000000000000', :'ana', null, 'owner', 1),
  (gen_random_uuid(), '63000000-0000-4000-8000-000000000000', null, 'Tom', 'member', 1);
-- And the hidden one with Ben.
select private.member_id(:'ana', :'ben') as pair \gset
select tests.add_member(:'pair', :'ana'), tests.add_member(:'pair', :'ben');

delete from auth.users where id = :'ana';
select tests.login(:'cleo');
select set_eq(
  format('select * from tests.members(%L)', :'trip'),
  $$ values (null, 'member', 9::bigint, false), ('Ben Roth', 'member', 4, false),
    ('Cleo Marin', 'owner', 9, false), ('Tom', 'member', 7, false), (null, 'member', 8, false) $$,
  'the next owner is the person who joined first, no placeholder and no deleted account'
);
reset role;
select results_eq(
  format($$
    select g.name, g.rev, g.deleted_at is not null, m.role, m.rev, m.left_name
    from public.groups g join public.group_members m on m.group_id = g.id
    where m.user_id = %L order by g.name
  $$, :'ana'),
  $$
    values ('Ana and Tom', 2::bigint, true, 'member', 2::bigint, null::text),
      ('Lisbon Trip', 9, false, 'member', 9, null),
      ('Old', 22, false, 'member', 22, null),
      (null, 4, false, 'member', 4, null)
  $$,
  'a group without anybody to take over is deleted, the hidden one stays open, and her old name is gone'
);
-- Her token still works for up to an hour.
select set_config('request.jwt.claims',
  json_build_object('sub', :'ana', 'role', 'authenticated')::text, true);
set local role authenticated;
select is(tests.visible(), '', 'she cannot read the groups any more, although she is still a member');

select * from finish();
rollback;
