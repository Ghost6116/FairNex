-- The activity log, which fills itself, and the comments, which nothing writes yet. The table of what is logged is
-- in docs/SYNC_CONTRACT.md, section 2.
begin;
\ir support/helpers.psql
select plan(52);

select tests.create_user('ana@example.com', 'Ana', 'a11a0000-0000-4000-8000-000000000001') as ana \gset
select tests.create_user('ben@example.com', 'Ben', 'b0b00000-0000-4000-8000-000000000002') as ben \gset
select tests.create_user('cleo@example.com', 'Cleo') as cleo \gset
\set trip 60000000-0000-4000-8000-000000000003
\set tom 70000000-0000-4000-8000-000000000001
\set pair 4264b7ab-a6df-5ff4-8e14-f2f6648c01db

-- Everything that was logged since the last call, as "who action thing", and takes it out of the log. An id that
-- is not the one the test expects shows up as "?". A "!" says that the last number in the log is not the one that
-- the group has now. created_at is the start of this test: the tests over HTTP leave other rows in the database.
create function tests.news() returns text language sql security definer
as $$
  with news as (delete from public.activity_log where created_at = now() returning *),
    numbers as (select group_id, max(rev) as rev from news group by group_id)
  select string_agg(concat_ws(' ', coalesce(p.display_name, 'system'), n.action, n.entity_type,
    case n.entity_id
      when '60000000-0000-4000-8000-000000000003' then 'trip'
      when '61000000-0000-4000-8000-000000000000' then 'home'
      when '70000000-0000-4000-8000-000000000001' then 'Tom'
      when 'd5089821-ec6e-5ec3-a97c-3512e2c1324b' then 'Ana'
      when '3cd922ad-efeb-5cb7-ab1e-266b5834763a' then 'Ben'
      when 'e0e00000-0000-4000-8000-000000000004' then 'dinner'
      when 'd0000000-0000-4000-8000-000000000005' then 'payment'
      else '?'
    end, case when g.rev <> numbers.rev then '!' end), ', ' order by n.id)
  from news n
  join numbers on numbers.group_id = n.group_id
  join public.groups g on g.id = n.group_id
  left join public.profiles p on p.id = n.actor_id
$$;
create function tests.save_expense(p_changes jsonb default '{}') returns jsonb language sql
as $$
  select tests.write('save_expense', '{"id": "e0e00000-0000-4000-8000-000000000004",
    "group_id": "60000000-0000-4000-8000-000000000003", "description": "Dinner", "total_minor": 3000,
    "currency": "EUR", "split_method": "equal", "expense_date": "2026-12-20",
    "payers": [{"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "paid_minor": 3000}],
    "splits": [{"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "owed_minor": 3000, "weight": null}]}'
    || p_changes)
$$;
grant execute on all functions in schema tests to authenticated;

-- What is logged. -------------------------------------------------------------------------------------

select tests.login(:'ana');
select tests.write('save_group', '{"id": "60000000-0000-4000-8000-000000000003", "name": "Lisbon Trip",
  "type": "trip", "default_currency": "EUR"}');
select is(tests.news(), 'Ana created group trip', 'a new group is one row, not a second one for its owner');
select tests.write('save_group', '{"id": "60000000-0000-4000-8000-000000000003", "name": "Porto"}');
select is(tests.news(), 'Ana updated group trip', 'an edited group');
select tests.write('save_group', '{"id": "60000000-0000-4000-8000-000000000003"}' || change)
from (values ('{"type": "home"}'::jsonb), ('{"default_currency": "USD"}'), ('{"default_currency": "EUR"}'),
  ('{"simplify_debts": true}')) as changes (change);
select is(
  tests.news(), 'Ana updated group trip, Ana updated group trip, Ana updated group trip, Ana updated group trip',
  'each of its values counts'
);
select tests.write('save_group', '{"id": "60000000-0000-4000-8000-000000000003", "name": "Porto"}');
select is(tests.news(), null, 'saving the same values again is no news');

select tests.write('save_group_member', '{"group_id": "60000000-0000-4000-8000-000000000003",
  "id": "70000000-0000-4000-8000-000000000001", "placeholder_name": "Tom"}');
select is(tests.news(), 'Ana created member Tom', 'a new member');
select tests.write('save_group_member', '{"group_id": "60000000-0000-4000-8000-000000000003",
  "id": "70000000-0000-4000-8000-000000000001", "placeholder_name": "Tom"}');
select is(tests.news(), null, 'the same name again is no news');
select tests.write('save_group_member', '{"group_id": "60000000-0000-4000-8000-000000000003",
  "id": "70000000-0000-4000-8000-000000000001", "placeholder_name": "Tomás"}');
select is(tests.news(), 'Ana updated member Tom', 'a new name for a placeholder');
select tests.write('remove_group_member', '{"group_id": "60000000-0000-4000-8000-000000000003",
  "id": "70000000-0000-4000-8000-000000000001"}');
select is(tests.news(), 'Ana deleted member Tom', 'a member who was removed');
select tests.write('save_group_member', '{"group_id": "60000000-0000-4000-8000-000000000003",
  "id": "70000000-0000-4000-8000-000000000001", "placeholder_name": "Tom B."}');
select is(tests.news(), 'Ana created member Tom', 'somebody who is back, also with a new name, is one row');

reset role;
select tests.add_member(:'trip', :'ben');
delete from public.activity_log where created_at = now();
select tests.login(:'ben');
select tests.write('save_profile', '{"display_name": "Benny"}');
select is(tests.news(), null, 'the own name of a person is no news');

select tests.save_expense();
select is(tests.news(), 'Benny created expense dinner', 'a new expense, once, whatever its parts are');
select tests.save_expense('{"splits": [{"member_id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a", "owed_minor": 3000,
  "weight": null}]}');
select is(tests.news(), 'Benny updated expense dinner', 'an edit of the shares alone');
select tests.save_expense('{"deleted": true}');
select is(tests.news(), 'Benny deleted expense dinner', 'a deleted expense');
select tests.save_expense();
select is(tests.news(), null, 'saving a deleted expense');
select tests.save_expense('{"id": "e0e00000-0000-4000-8000-000000000005", "deleted": true}');
select is(tests.news(), null, 'a new expense that arrives already deleted');

select tests.write('add_settlement', '{"id": "d0000000-0000-4000-8000-000000000005",
  "group_id": "60000000-0000-4000-8000-000000000003", "from_member": "3cd922ad-efeb-5cb7-ab1e-266b5834763a",
  "to_member": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "amount_minor": 1500, "currency": "EUR", "method": "cash",
  "settled_on": "2026-12-21"}');
select is(tests.news(), 'Benny created settlement payment', 'a payment');
select tests.login(:'ana');
select tests.write('add_settlement', '{"id": "37f2cb5f-92f0-5fb3-a426-87cee448f39f",
  "group_id": "60000000-0000-4000-8000-000000000003", "reverses_id": "d0000000-0000-4000-8000-000000000005"}');
select is(tests.news(), 'Ana undone settlement payment', 'an undo names the payment that was undone');
select tests.login(:'ben');
select tests.write('add_settlement', '{"id": "37f2cb5f-92f0-5fb3-a426-87cee448f39f",
  "group_id": "60000000-0000-4000-8000-000000000003", "reverses_id": "d0000000-0000-4000-8000-000000000005"}');
select is(tests.news(), null, 'the same undo from a second phone');

-- A refused write leaves nothing, and a repeated one adds nothing.
select throws_ok(
  $$ select tests.save_expense('{"id": "e0e00000-0000-4000-8000-000000000006", "total_minor": 1}') $$, 'PT422',
  'sums_do_not_match', 'a wrong expense is refused'
);
select tests.write('save_group_member', '{"group_id": "60000000-0000-4000-8000-000000000003",
  "id": "70000000-0000-4000-8000-000000000001", "placeholder_name": "Thomas"}',
  p_op => '0b000000-0000-4000-8000-000000000001') from generate_series(1, 2);
select is(tests.news(), 'Benny updated member Tom', 'a refused write leaves no row, a repeated one adds none');

-- Leaving. The next owner gets no row, a group that ends with the last person does.
select tests.login(:'ana');
select tests.write('remove_group_member', '{"group_id": "60000000-0000-4000-8000-000000000003",
  "id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b"}');
select is(tests.news(), 'Ana deleted member Ana', 'the owner leaves, and nothing is said about the role');
select tests.login(:'ben');
select tests.write('remove_group_member', '{"group_id": "60000000-0000-4000-8000-000000000003",
  "id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a"}');
reset role;
select results_eq(
  format('select entity_type, rev from public.activity_log where group_id = %L order by id', :'trip'),
  format('select entity_type, rev from public.groups, unnest(array[%L, %L]) as entity_type where id = %L', 'member',
    'group', :'trip'),
  'both rows of one change have the number that the group has after it'
);
select tests.login(:'ben');
select is(tests.news(), 'Benny deleted member Ben, Benny deleted group trip', 'the last person leaves');

select tests.write('save_group', '{"id": "61000000-0000-4000-8000-000000000000", "name": "Home", "type": "home",
  "default_currency": "EUR"}');
select tests.news();
select tests.write('delete_group', '{"group_id": "61000000-0000-4000-8000-000000000000"}');
select is(tests.news(), 'Benny deleted group home', 'a group that its owner deletes');

-- The hidden group of two friends. ----------------------------------------------------------------------

reset role;
create function tests.friend_id() returns uuid language sql security definer
as $$ select id from public.friendships where deleted_at is null and created_at = now() $$;
grant execute on function tests.friend_id() to authenticated;

select tests.login(:'ana');
select tests.write('request_friend', '{"email": "ben@example.com"}');
select tests.login(:'ben');
select tests.write('answer_friend_request', jsonb_build_object('id', tests.friend_id(), 'accept', true));
select tests.write('save_group', jsonb_build_object('id', :'pair', 'default_currency', 'INR'));
select tests.write('save_profile', '{"display_name": "Ben"}');
select is(tests.news(), null, 'neither the friendship nor the hidden group is news');
select tests.save_expense(jsonb_build_object('group_id', :'pair', 'id', 'e0e00000-0000-4000-8000-000000000007',
  'currency', 'INR',
  'payers', jsonb_build_array(jsonb_build_object('member_id', extensions.uuid_generate_v5(:'pair', :'ana'),
    'paid_minor', 3000)),
  'splits', jsonb_build_array(jsonb_build_object('member_id', extensions.uuid_generate_v5(:'pair', :'ana'),
    'owed_minor', 3000, 'weight', null))));
select is(tests.news(), 'Ben created expense ?', 'an expense in it is');
select tests.write('remove_friend', jsonb_build_object('id', tests.friend_id()));
select tests.write('request_friend', '{"email": "ana@example.com"}');
select tests.login(:'ana');
select tests.write('answer_friend_request', jsonb_build_object('id', tests.friend_id(), 'accept', true));
select is(tests.news(), null, 'closing it and opening it again is not');

-- A deleted account. The system does this, not a person.
select tests.write('save_group', '{"id": "61000000-0000-4000-8000-000000000009", "name": "Flat", "type": "home",
  "default_currency": "EUR"}');
select tests.write('save_group', '{"id": "62000000-0000-4000-8000-000000000000", "name": "Shared", "type": "home",
  "default_currency": "EUR"}');
select tests.write('save_group_member', jsonb_build_object('group_id', '62000000-0000-4000-8000-000000000000',
  'id', extensions.uuid_generate_v5('62000000-0000-4000-8000-000000000000', :'ben'), 'user_id', :'ben'));
reset role;
select set_config('request.jwt.claims', '', true);
delete from public.activity_log where created_at = now();
delete from auth.users where id = :'ana';
select results_eq(
  'select group_id, actor_id, action, entity_type, entity_id, rev from public.activity_log where created_at = now()',
  $$ values ('61000000-0000-4000-8000-000000000009'::uuid, null::uuid, 'deleted', 'group',
    '61000000-0000-4000-8000-000000000009'::uuid, 2::bigint) $$,
  'only the group that ends with her is news. She stays a member of the others'
);

select is(
  (select rev from public.groups where id = '61000000-0000-4000-8000-000000000009'), 2::bigint,
  'and its row has the last number of that group'
);

-- What a row holds, and who may read it. -----------------------------------------------------------------

select columns_are(
  'public', 'activity_log',
  array['id', 'group_id', 'actor_id', 'action', 'entity_type', 'entity_id', 'rev', 'created_at'],
  'a row holds no amount and no text'
);

select tests.create_user('ada@example.com', 'Ada', 'ada00000-0000-4000-8000-000000000001') as ada \gset
select tests.login(:'ada');
select tests.write('save_group', '{"id": "64000000-0000-4000-8000-000000000000", "name": "Books", "type": "other",
  "default_currency": "EUR"}');
select tests.save_expense(jsonb_build_object('group_id', '64000000-0000-4000-8000-000000000000',
  'id', 'e0e00000-0000-4000-8000-000000000008',
  'payers', jsonb_build_array(jsonb_build_object('paid_minor', 3000,
    'member_id', extensions.uuid_generate_v5('64000000-0000-4000-8000-000000000000', :'ada'))),
  'splits', jsonb_build_array(jsonb_build_object('owed_minor', 3000, 'weight', null,
    'member_id', extensions.uuid_generate_v5('64000000-0000-4000-8000-000000000000', :'ada')))));
reset role;
select tests.add_member('64000000-0000-4000-8000-000000000000', :'ben');
insert into public.comments (id, expense_id, group_id, author_id, body, rev)
values ('c0000000-0000-4000-8000-000000000001', 'e0e00000-0000-4000-8000-000000000008',
  '64000000-0000-4000-8000-000000000000', :'ada', E'Which one?\nThe blue one.', 4);

-- How many rows of this group the signed-in user can read: in the log, and comments.
create function tests.readable() returns text language sql
as $$
  select format('%s %s',
    (select count(*) from public.activity_log where group_id = '64000000-0000-4000-8000-000000000000'),
    (select count(*) from public.comments where group_id = '64000000-0000-4000-8000-000000000000'))
$$;
grant execute on function tests.readable() to authenticated;

select tests.login(:'ada');
select is(tests.readable(), '3 1', 'the owner reads all of it');
select results_eq(
  'select action, entity_type, entity_id, actor_id, rev, created_at from public.activity_log order by id limit 2',
  format($$ values ('created', 'group', '64000000-0000-4000-8000-000000000000'::uuid, %1$L::uuid, 1::bigint, now()),
    ('created', 'expense', 'e0e00000-0000-4000-8000-000000000008', %1$L, 2, now()) $$, :'ada'),
  'in the order it happened, each with the number of its change'
);
select tests.login(:'ben');
select is(tests.readable(), '3 1', 'a member does too, also what was before they came');
select tests.login(:'cleo');
select is(tests.readable(), '0 0', 'a stranger reads nothing');
reset role;
update public.group_members set deleted_at = now()
where group_id = '64000000-0000-4000-8000-000000000000' and user_id = :'ben';
select tests.login(:'ben');
select is(tests.readable(), '0 0', 'nor does somebody who left');
reset role;
update public.profiles set status = 'disabled' where id = :'ada';
select tests.login(:'ada');
select is(tests.readable(), '0 0', 'nor a disabled account');
reset role;
update public.profiles set status = 'active' where id = :'ada';
select tests.login_anon();
select throws_ok('select from public.' || name, '42501', null, 'somebody who is not signed in cannot read ' || name)
from unnest(array['activity_log', 'comments']) as name;

select tests.login(:'ada');
select throws_ok(
  statement, '42501', 'permission denied for table ' || name, format('nobody writes directly: %s in %s', what, name)
)
from (values
  ('activity_log', 'adding', $$ insert into public.activity_log (group_id, actor_id, action, entity_type, entity_id, rev)
    values ('64000000-0000-4000-8000-000000000000', auth.uid(), 'deleted', 'group', gen_random_uuid(), 1) $$),
  ('activity_log', 'changing', $$ update public.activity_log set action = 'deleted' $$),
  ('activity_log', 'deleting', 'delete from public.activity_log'),
  ('comments', 'adding', $$ insert into public.comments (id, expense_id, group_id, author_id, body, rev)
    values (gen_random_uuid(), 'e0e00000-0000-4000-8000-000000000008', '64000000-0000-4000-8000-000000000000',
      auth.uid(), 'Hi', 1) $$),
  ('comments', 'changing', $$ update public.comments set body = 'Hi' $$),
  ('comments', 'deleting', 'delete from public.comments')
) as direct (name, what, statement);

-- The rules of the tables, for every later function that writes them. --------------------------------------

reset role;
select throws_ok(
  format('insert into public.comments (id, expense_id, group_id, author_id, body, rev)
    values (gen_random_uuid(), %L, %L, %L, %L, 1)', 'e0e00000-0000-4000-8000-000000000008', group_id, :'ada', body),
  state, null, 'refused: a comment ' || what
)
from (values
  ('64000000-0000-4000-8000-000000000000', '', '23514', 'without a text'),
  ('64000000-0000-4000-8000-000000000000', repeat('x', 2001), '23514', 'of 2,001 characters'),
  ('62000000-0000-4000-8000-000000000000', 'Hi', '23503', 'in another group than its expense')
) as bad (group_id, body, state, what);
select lives_ok(
  format('insert into public.comments (id, expense_id, group_id, author_id, body, rev)
    values (gen_random_uuid(), %L, %L, %L, %L, 1)', 'e0e00000-0000-4000-8000-000000000008',
    '64000000-0000-4000-8000-000000000000', :'ada', repeat('😀', 2000)),
  '2,000 characters are fine'
);
select throws_ok(
  format('insert into public.activity_log (group_id, action, entity_type, entity_id, rev)
    values (%L, %L, %L, gen_random_uuid(), 1)', :'trip', action, entity_type),
  '23514', null, 'refused in the log: ' || action || ' ' || entity_type
)
from (values ('read', 'group'), ('created', 'comment')) as bad (action, entity_type);

select col_not_null('public', name, 'rev', 'every row has a number: ' || name)
from unnest(array['comments', 'activity_log']) as name;

select * from finish();
rollback;
