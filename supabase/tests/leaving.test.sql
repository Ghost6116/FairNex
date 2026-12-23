-- remove_group_member (also: leaving), delete_group, and the currency of a group that has amounts. What somebody
-- who left means for an expense or a payment is tested with those.
begin;
\ir support/helpers.psql
select plan(66);

select tests.create_user('ana@example.com', 'Ana Silva', 'a11a0000-0000-4000-8000-000000000001') as ana \gset
select tests.create_user('ben@example.com', 'Ben Roth', 'b0b00000-0000-4000-8000-000000000002') as ben \gset
select tests.create_user('cleo@example.com', 'Cleo Marin', 'c1e00000-0000-4000-8000-000000000009') as cleo \gset
select tests.create_user('dan@example.com', 'Dan', 'da000000-0000-4000-8000-000000000004') as dan \gset
select tests.create_user('eve@example.com', 'Eve') as eve \gset
\set trip 60000000-0000-4000-8000-000000000003
\set home 61000000-0000-4000-8000-000000000000
\set pair 4264b7ab-a6df-5ff4-8e14-f2f6648c01db

create function tests.person(p_name text, p_group_id uuid default '60000000-0000-4000-8000-000000000003')
returns uuid language sql immutable
as $$
  select case p_name
    when 'Ana' then extensions.uuid_generate_v5(p_group_id, 'a11a0000-0000-4000-8000-000000000001')
    when 'Ben' then extensions.uuid_generate_v5(p_group_id, 'b0b00000-0000-4000-8000-000000000002')
    when 'Cleo' then extensions.uuid_generate_v5(p_group_id, 'c1e00000-0000-4000-8000-000000000009')
    when 'Dan' then extensions.uuid_generate_v5(p_group_id, 'da000000-0000-4000-8000-000000000004')
    when 'Tom' then '70000000-0000-4000-8000-000000000001'
    when 'Zoe' then '70000000-0000-4000-8000-000000000002'
  end
$$;
create function tests.remove(p_name text, p_changes jsonb default '{}') returns jsonb language sql
as $$
  select tests.write('remove_group_member', jsonb_build_object(
    'group_id', '60000000-0000-4000-8000-000000000003', 'id', tests.person(p_name)) || p_changes)
$$;
create function tests.pay(p_from text, p_to text, p_amount bigint) returns jsonb language sql
as $$
  select tests.write('add_settlement', jsonb_build_object('id', gen_random_uuid(),
    'group_id', '60000000-0000-4000-8000-000000000003', 'from_member', tests.person(p_from),
    'to_member', tests.person(p_to), 'amount_minor', p_amount, 'currency', 'EUR', 'method', 'cash',
    'settled_on', '2026-12-21'))
$$;
-- An expense of one person for themselves: nobody owes anything.
create function tests.alone(p_group_id uuid, p_name text, p_changes jsonb default '{}') returns jsonb language sql
as $$
  select tests.write('save_expense', jsonb_build_object('id', 'e0e00000-0000-4000-8000-000000000004',
    'group_id', p_group_id, 'description', 'Book', 'total_minor', 900, 'currency', 'EUR', 'split_method', 'equal',
    'expense_date', '2026-12-20',
    'payers', jsonb_build_array(jsonb_build_object('member_id', tests.person(p_name, p_group_id),
      'paid_minor', 900)),
    'splits', jsonb_build_array(jsonb_build_object('member_id', tests.person(p_name, p_group_id),
      'owed_minor', 900, 'weight', null))) || p_changes)
$$;
-- The members of a group, as postgres sees them: "name role rev", in brackets with the name of that day for
-- somebody who left. The last one is the group.
create function tests.members(p_group_id uuid default '60000000-0000-4000-8000-000000000003') returns text
language sql security definer
as $$
  select string_agg(
    case when m.deleted_at is null
      then concat_ws(' ', coalesce(p.display_name, m.placeholder_name, '-'), role, m.rev)
      else format('(%s %s %s)', coalesce(m.left_name, m.placeholder_name, '-'), role, m.rev) end,
    ', ' order by coalesce(p.display_name, m.placeholder_name, m.left_name, '-')
  ) || (select format(', group %s%s', rev, case when deleted_at is null then '' else ' deleted' end)
    from public.groups where id = p_group_id)
  from public.group_members m left join public.profiles p on p.id = m.user_id
  where m.group_id = p_group_id
$$;
-- What the signed-in user gets for leaving, removing and deleting.
create function tests.refused(p_key text, p_who text) returns setof text language sql
as $$
  select throws_ok(statement, 'PT403', p_key, format('%s cannot %s', p_who, what))
  from (values
    ($q$ select tests.remove('Tom') $q$, 'remove somebody'),
    ($q$ select tests.remove('Ben') $q$, 'leave as Ben'),
    ($q$ select tests.remove('nobody', '{"id": "70000000-0000-4000-8000-000000000009"}') $q$, 'find out who is there'),
    ($q$ select tests.write('delete_group', '{"group_id": "60000000-0000-4000-8000-000000000003"}') $q$,
      'delete the group')
  ) as writes (statement, what)
$$;
grant execute on all functions in schema tests to authenticated;

select tests.login(:'ana');
select tests.write('save_group', '{"id": "60000000-0000-4000-8000-000000000003", "name": "Lisbon Trip",
  "type": "trip", "default_currency": "EUR"}');
select tests.write('save_group_member', jsonb_build_object('group_id', :'trip', 'id', tests.person(name),
  'placeholder_name', name))
from unnest(array['Tom', 'Zoe']) as name;
select tests.write('save_group', '{"id": "61000000-0000-4000-8000-000000000000", "name": "Home",
  "type": "home", "default_currency": "EUR"}');
reset role;
select tests.add_member(:'trip', who::uuid) from unnest(array[:'ben', :'cleo', :'dan']) as who;
insert into public.groups (id, type, default_currency, created_by, rev) values (:'pair', 'direct', 'EUR', :'ana', 0);
select tests.add_member(:'pair', who::uuid) from unnest(array[:'ana', :'ben']) as who;

-- The balance. ----------------------------------------------------------------------------------------

select tests.login(:'ben');
select tests.pay('Tom', 'Ben', 500);
select throws_ok(
  $$ select tests.remove('Ben') $$, 'PT409', 'member_has_balance', 'somebody who owes something cannot leave'
);
select tests.login(:'ana');
select throws_ok(
  $$ select tests.remove('Tom') $$, 'PT409', 'member_has_balance', 'nor be removed when they are owed something'
);
select is(
  tests.members(),
  'Ana Silva owner 1, Ben Roth member 4, Cleo Marin member 5, Dan member 6, Tom member 2, Zoe member 3, group 7',
  'nothing changed'
);
select tests.pay('Ben', 'Tom', 500);
select tests.alone(:'trip', 'Ben');

-- Removing somebody else. -------------------------------------------------------------------------------

select tests.login(:'ben');
select throws_ok(
  format('select tests.remove(%L)', name), 'PT403', 'not_owner', 'only the owner can remove ' || name
)
from unnest(array['Tom', 'Cleo', 'Ana']) as name;
select tests.pay('Cleo', 'Ana', 1);
select throws_ok(
  $$ select tests.remove('Cleo') $$, 'PT403', 'not_owner', 'this comes before the balance'
);
select tests.pay('Ana', 'Cleo', 1);

select tests.login(:'ana');
select is(tests.remove('Tom'), '{"status": "ok", "rev": 12}', 'the owner removes somebody without an account');
select is(
  tests.members(),
  'Ana Silva owner 1, Ben Roth member 4, Cleo Marin member 5, Dan member 6, (Tom member 12), Zoe member 3, group 12',
  'he keeps his name, and only his row and the group get the new number'
);
select is(tests.remove('Tom'), '{"status": "gone", "rev": 12}', 'a second time: gone, with his number');
select is(
  (select m - 'deleted_at' from jsonb_array_elements(api.sync_group(:'trip', 12) -> 'members') as m
    where m ->> 'name' = 'Tom'),
  '{"id": "70000000-0000-4000-8000-000000000001", "user_id": null, "name": "Tom", "avatar_path": null,
    "role": "member", "rev": 12}',
  'the devices get him with every page'
);
select tests.login(:'ben');
select is(tests.remove('Tom') ->> 'status', 'gone', 'gone comes before the question who is the owner');

select throws_ok(
  format('select tests.remove(%L, %L)', name, changes), state, key, format('%s: %s', key, what)
)
from (values
  ('Ben', '{"id": null}', 'PT422', 'invalid_payload', 'no member'),
  ('Ben', '{"group_id": "trip"}', 'PT422', 'invalid_payload', 'a word as the group'),
  ('Ben', '{"left_name": "Eve"}', 'PT422', 'invalid_payload', 'another key'),
  ('nobody', '{"id": "70000000-0000-4000-8000-000000000009"}', 'PT404', 'member_not_found',
    'somebody who does not exist'),
  ('nobody', format('{"id": "%s"}', tests.person('Ana', :'home')), 'PT404', 'member_not_found',
    'a member of another group'),
  ('nobody', format('{"group_id": "%s", "id": "%s"}', :'pair', tests.person('Ben', :'pair')),
    'PT422', 'invalid_payload', 'leaving the hidden group of two friends')
) as bad (name, changes, state, key, what);

-- Leaving. --------------------------------------------------------------------------------------------

select is(tests.remove('Ben'), '{"status": "ok", "rev": 13}', 'Ben leaves by himself');
select is(api.sync_group(:'trip'), null, 'the group is gone for him');
select throws_ok(
  $$ select tests.remove('Ben') $$, 'PT403', 'not_a_member', 'a second request gets the answer of a stranger'
);
select tests.write('save_profile', '{"display_name": "Benjamin"}');
select tests.login(:'ana');
select results_eq(
  format('select m ->> ''name'', m -> ''rev'', (m ->> ''deleted_at'')::timestamptz
    from jsonb_array_elements(api.sync_group(%L) -> ''members'') as m where m ->> ''id'' = %L',
    :'trip', tests.person('Ben')),
  $$ values ('Ben Roth', '13'::jsonb, now()) $$, 'the others see him with the name of that day'
);

-- The owner leaves. Zoe has no account, Dan's account is deleted, Cleo and Eve joined at the same time.
reset role;
select tests.add_member(:'trip', :'eve');
update public.group_members set joined_at = now() - interval '2 days'
where group_id = :'trip' and user_id in (:'cleo', :'eve');
update public.group_members set joined_at = now() - interval '9 days'
where group_id = :'trip' and id in (tests.person('Zoe'), tests.person('Dan'));
delete from auth.users where id = :'dan';
select case when tests.person('Cleo') < private.member_id(:'trip', :'eve') then 'Cleo Marin' else 'Eve' end as next,
  case when tests.person('Cleo') < private.member_id(:'trip', :'eve') then :'cleo' else :'eve' end as next_id,
  case when tests.person('Cleo') < private.member_id(:'trip', :'eve') then :'eve' else :'cleo' end as last_id \gset
select tests.login(:'ana');
select is(tests.remove('Ana'), '{"status": "ok", "rev": 16}', 'the owner leaves');
reset role;
select results_eq(
  $$ select coalesce(p.display_name, '-'), m.role, m.rev, m.deleted_at is null
     from public.group_members m join public.profiles p on p.id = m.user_id
     where m.group_id = '60000000-0000-4000-8000-000000000003' and m.rev = 16 order by m.deleted_at is null $$,
  format($$ values ('Ana Silva', 'member', 16::bigint, false), (%L, 'owner', 16, true) $$, :'next'),
  'the person with an account who joined first is the owner, of two the one with the smaller id'
);

-- The new owner can remove a deleted account.
select tests.login(:'next_id');
select is(tests.remove('Dan') ->> 'status', 'ok', 'a deleted account can be removed');
select ok(
  tests.members() like '%(- member 17)%', 'it has no name of that day'
);
select tests.write('remove_group_member', jsonb_build_object('group_id', :'trip',
  'id', private_id)) from (select extensions.uuid_generate_v5(:'trip', :'next_id') as private_id) as own;

-- The last one with an account leaves. Zoe and Tom still owe each other something.
select tests.login(:'last_id');
select tests.write('save_group_member', jsonb_build_object('group_id', :'trip', 'id', tests.person('Tom'),
  'placeholder_name', 'Tom'));
select tests.pay('Tom', 'Zoe', 700);
select is(
  tests.write('remove_group_member',
    jsonb_build_object('group_id', :'trip', 'id', extensions.uuid_generate_v5(:'trip', :'last_id')),
    p_op => '0b000000-0000-4000-8000-000000000001', p_seq => 1000),
  '{"status": "ok", "rev": 21}', 'the last person with an account leaves'
);
select ok(tests.members() like '%, Tom member 19, Zoe member 3, group 21 deleted', 'the group is deleted');
select is(
  tests.write('remove_group_member',
    jsonb_build_object('group_id', :'trip', 'id', extensions.uuid_generate_v5(:'trip', :'last_id')),
    p_op => '0b000000-0000-4000-8000-000000000001', p_seq => 1000),
  '{"status": "ok", "rev": 21}', 'the same request again gets the same answer'
);

-- Whose group it is. ------------------------------------------------------------------------------------

select tests.refused('not_a_member', 'the last owner of a deleted group');
reset role;
update public.groups set deleted_at = null where id = :'trip';
update public.group_members set deleted_at = null, left_name = null where group_id = :'trip' and user_id = :'cleo';
update public.group_members set role = 'owner' where group_id = :'trip' and user_id = :'cleo';
select tests.login(:'ben');
select tests.refused('not_a_member', 'somebody who left');
reset role;
update public.profiles set status = 'disabled' where id = :'cleo';
select tests.login(:'cleo');
select tests.refused('account_disabled', 'an owner whose account is disabled');
reset role;
update public.profiles set status = 'active' where id = :'cleo';
select tests.create_user('fay@example.com', 'Fay') as fay \gset
select tests.login(:'fay');
select tests.refused('not_a_member', 'a stranger');
select tests.login_anon();
select throws_ok(
  format('select tests.write(%L, %L)', function, '{}'), '42501', 'permission denied for schema api',
  'somebody who is not signed in: ' || function
)
from unnest(array['remove_group_member', 'delete_group']) as function;

-- Late requests. A person who came back does not leave again because of an old one.
select tests.login(:'cleo');
select tests.write('save_group_member', jsonb_build_object('group_id', :'trip', 'id', tests.person('Zoe'),
  'placeholder_name', 'Zoe'), p_seq => 2000) -> 'rev' as rev \gset
select is(
  tests.write('remove_group_member', jsonb_build_object('group_id', :'trip', 'id', tests.person('Zoe')),
    p_seq => 1999),
  jsonb_build_object('status', 'stale', 'rev', :rev), 'a late removal changes nothing'
);

-- The currency of a group with amounts. -------------------------------------------------------------------

select tests.login(:'ana');
\set usd '{"id": "61000000-0000-4000-8000-000000000000", "default_currency": "USD"}'
\set eur '{"id": "61000000-0000-4000-8000-000000000000", "default_currency": "EUR"}'
select tests.write('save_group', :'usd');
select is(tests.write('save_group', :'eur') ->> 'status', 'ok', 'without amounts the currency can change');
select tests.alone(:'home', 'Ana', '{"id": "e0e00000-0000-4000-8000-000000000005"}');
select throws_ok(
  format('select tests.write(%L, %L)', 'save_group', :'usd'), 'PT409', 'currency_locked',
  'with an expense it stays'
);
select throws_ok(
  format('select tests.write(%L, %L)', 'save_group', :'usd'::jsonb || '{"name": ""}'), 'PT422', 'invalid_payload',
  'a wrong payload comes first'
);
select is(
  tests.write('save_group', :'eur'::jsonb || '{"name": "Flat", "type": "couple"}') ->> 'status', 'ok',
  'everything else can change, and the same currency is no change'
);
select tests.alone(:'home', 'Ana', '{"id": "e0e00000-0000-4000-8000-000000000005", "deleted": true}');
select is(tests.write('save_group', :'usd') ->> 'status', 'ok', 'a deleted expense does not count');
select throws_ok(
  format('select tests.alone(%L, %L, %L)', :'home', 'Ana', '{"id": "e0e00000-0000-4000-8000-000000000006"}'),
  'PT409', 'currency_mismatch', 'an expense in the old currency that arrives now is refused'
);

select tests.write('save_group', '{"id": "4264b7ab-a6df-5ff4-8e14-f2f6648c01db", "default_currency": "INR"}');
select tests.write('add_settlement', jsonb_build_object('id', 'd0000000-0000-4000-8000-000000000005',
  'group_id', :'pair', 'from_member', tests.person('Ana', :'pair'), 'to_member', tests.person('Ben', :'pair'),
  'amount_minor', 5, 'currency', 'INR', 'method', 'upi', 'settled_on', '2026-12-21'));
select tests.write('add_settlement', jsonb_build_object('id', '37f2cb5f-92f0-5fb3-a426-87cee448f39f',
  'group_id', :'pair', 'reverses_id', 'd0000000-0000-4000-8000-000000000005'));
select throws_ok(
  $$ select tests.write('save_group',
    '{"id": "4264b7ab-a6df-5ff4-8e14-f2f6648c01db", "default_currency": "EUR"}') $$,
  'PT409', 'currency_locked', 'a payment locks it too, also one that was undone, and also between two friends'
);

-- Deleting a group. ---------------------------------------------------------------------------------------

select throws_ok(
  format('select tests.write(%L, %L)', 'delete_group', payload), state, key, format('%s: %s', key, what)
)
from (values
  ('{}', 'PT422', 'invalid_payload', 'no group'),
  ('{"group_id": "61000000-0000-4000-8000-000000000000", "id": "61000000-0000-4000-8000-000000000000"}',
    'PT422', 'invalid_payload', 'another key'),
  ('{"group_id": "4264b7ab-a6df-5ff4-8e14-f2f6648c01db"}', 'PT422', 'invalid_payload',
    'the hidden group of two friends')
) as bad (payload, state, key, what);
reset role;
select tests.add_member(:'home', :'ben');
select tests.login(:'ben');
select throws_ok(
  $$ select tests.write('delete_group', '{"group_id": "61000000-0000-4000-8000-000000000000"}') $$,
  'PT403', 'not_owner', 'only the owner can delete a group'
);
select tests.write('add_settlement', jsonb_build_object('id', gen_random_uuid(), 'group_id', :'home',
  'from_member', tests.person('Ana', :'home'), 'to_member', tests.person('Ben', :'home'), 'amount_minor', 5,
  'currency', 'USD', 'method', 'cash', 'settled_on', '2026-12-21')) -> 'rev' as rev \gset
select tests.login(:'ana');
select tests.write('save_group', '{"id": "61000000-0000-4000-8000-000000000000", "name": "Flat"}', p_seq => 5000)
  -> 'rev' as rev \gset
select is(
  tests.write('delete_group', '{"group_id": "61000000-0000-4000-8000-000000000000"}', p_seq => 4999),
  jsonb_build_object('status', 'stale', 'rev', :rev), 'a late deletion changes nothing'
);
reset role;
update public.groups set updated_at = now() - interval '1 day' where id = :'home';
select tests.login(:'ana');
select is(
  tests.write('delete_group', '{"group_id": "61000000-0000-4000-8000-000000000000"}',
    p_op => '0b000000-0000-4000-8000-000000000003', p_seq => 5001),
  jsonb_build_object('status', 'ok', 'rev', :rev + 1), 'the owner can, also with open balances'
);
select is(
  tests.write('delete_group', '{"group_id": "61000000-0000-4000-8000-000000000000"}',
    p_op => '0b000000-0000-4000-8000-000000000003', p_seq => 5001),
  jsonb_build_object('status', 'ok', 'rev', :rev + 1), 'the same request again gets the same answer'
);
select throws_ok(
  $$ select tests.write('delete_group', '{"group_id": "61000000-0000-4000-8000-000000000000"}', p_seq => 5002) $$,
  'PT403', 'not_a_member', 'a new request does not'
);
select throws_ok(
  format('select tests.alone(%L, %L, %L)', :'home', 'Ana', '{"currency": "USD"}'), 'PT403', 'not_a_member',
  'nobody can add anything to it'
);
select is(
  (select count(*) from public.groups where id = :'home')
    + (select count(*) from public.settlements where group_id = :'home'), 0::bigint, 'and nobody can read it'
);
reset role;
select results_eq(
  format('select rev, deleted_at, updated_at, (select count(*) from public.settlements where group_id = g.id)
    from public.groups g where id = %L', :'home'),
  format($$ values (%s::bigint, now(), now() - interval '1 day', 1::bigint) $$, :rev + 1),
  'its rows stay in the database'
);

select * from finish();
rollback;
