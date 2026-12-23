-- The live signal: when it is sent, what is in it, and who may listen. A test ends with a rollback, so nothing is
-- really sent here.
begin;
\ir support/helpers.psql
select plan(35);

select tests.create_user('ana@example.com', 'Ana', 'a11a0000-0000-4000-8000-000000000001') as ana \gset
select tests.create_user('ben@example.com', 'Ben', 'b0b00000-0000-4000-8000-000000000002') as ben \gset
select tests.create_user('cleo@example.com', 'Cleo') as cleo \gset
\set trip 60000000-0000-4000-8000-000000000003
\set home 61000000-0000-4000-8000-000000000000

-- realtime.send only warns when it cannot store a message, and every test below would then fail without a reason.
select ok(
  exists (
    select from pg_inherits
    where inhparent = 'realtime.messages'::regclass
      and inhrelid::regclass::text like '%messages_' || to_char(now() at time zone 'utc', 'YYYY_MM_DD')
  ),
  'Realtime has a table for the messages of today. If not: supabase db reset'
);

-- The groups that got a signal since the last call. Takes the messages out.
create function tests.signals() returns text language sql security definer
as $$
  with sent as (delete from realtime.messages where topic like 'group:%' returning topic)
  select string_agg(case topic
    when 'group:60000000-0000-4000-8000-000000000003' then 'trip'
    when 'group:61000000-0000-4000-8000-000000000000' then 'home'
    when 'group:4264b7ab-a6df-5ff4-8e14-f2f6648c01db' then 'hidden'
    else topic end, ', ' order by topic)
  from sent
$$;
-- Does what Realtime does when somebody wants to join a private topic: sets it, and looks whether the policies show
-- a message of that kind.
create function tests.may_listen(p_topic text, p_extension text default 'broadcast') returns boolean language sql
as $$
  select set_config('realtime.topic', p_topic, true);
  select exists (select from realtime.messages where extension = p_extension);
$$;
grant execute on all functions in schema tests to authenticated;
-- Realtime keeps messages for some days: these are from the app or another test.
select tests.signals() \g /dev/null

-- When it is sent. --------------------------------------------------------------------------------------

select tests.login(:'ana');
select tests.write('save_group',
  jsonb_build_object('id', id, 'name', 'Trip', 'type', 'trip', 'default_currency', 'EUR'))
from unnest(array[:'trip', :'home']) as id;
select is(tests.signals(), null, 'a new group: nobody listens yet');
select tests.write('save_group', '{"id": "60000000-0000-4000-8000-000000000003", "name": "Porto"}');
reset role;
select results_eq(
  $$ select topic, event, private, extension, payload - 'id' from realtime.messages where topic like 'group:%' $$,
  $$ values ('group:60000000-0000-4000-8000-000000000003', 'changed', true, 'broadcast', '{}'::jsonb) $$,
  'a changed group: one private message without any content'
);
select is(tests.signals(), 'trip', 'and none for the other group');

select tests.login(:'ana');
select tests.write('save_group_member', '{"group_id": "60000000-0000-4000-8000-000000000003",
  "id": "70000000-0000-4000-8000-000000000001", "placeholder_name": "Tom"}');
select is(tests.signals(), 'trip', 'a new member');
\set payment '{"id": "d0000000-0000-4000-8000-000000000005", "group_id": "60000000-0000-4000-8000-000000000003", "from_member": "70000000-0000-4000-8000-000000000001", "to_member": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "amount_minor": 1500, "currency": "EUR", "method": "cash", "settled_on": "2026-12-21"}'
select tests.write('add_settlement', :'payment');
select is(tests.signals(), 'trip', 'a payment');
select tests.write('add_settlement', :'payment');
select is(tests.signals(), null, 'the same payment again changes nothing, so there is no signal');
\set expense '{"id": "e0e00000-0000-4000-8000-000000000004", "group_id": "60000000-0000-4000-8000-000000000003", "description": "Book", "total_minor": 900, "currency": "EUR", "split_method": "equal", "expense_date": "2026-12-20", "payers": [{"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "paid_minor": 900}], "splits": [{"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "owed_minor": 900, "weight": null}]}'
select tests.write('save_expense', :'expense');
select is(tests.signals(), 'trip', 'an expense, once with all its parts');
select throws_ok(
  format('select tests.write(%L, %L)', 'save_expense', :'expense'::jsonb || '{"total_minor": 1}'), 'PT422',
  'sums_do_not_match', 'a wrong expense is refused'
);
select is(tests.signals(), null, 'without a signal');

reset role;
select tests.add_member(id::uuid, :'ben') from unnest(array[:'trip', :'home']) as id;
select tests.signals();
select tests.login(:'ben');
select tests.write('save_profile', '{"display_name": "Benny"}');
select is(tests.signals(), 'trip, home', 'a new name goes to all groups of the person');
select tests.write('save_profile', '{"locale": "de"}');
select is(tests.signals(), null, 'a new language to none');
select tests.login(:'ana');
select tests.write('delete_group', '{"group_id": "61000000-0000-4000-8000-000000000000"}');
select is(tests.signals(), 'home', 'a deleted group');

select tests.write('request_friend', '{"email": "ben@example.com"}');
select tests.login(:'ben');
select tests.write('answer_friend_request',
  jsonb_build_object('id', api.sync_overview() #>> '{incoming_requests,0,id}', 'accept', true));
select is(tests.signals(), null, 'the hidden group of new friends: nobody listens yet');
select tests.write('remove_friend', jsonb_build_object('id', api.sync_overview() #>> '{friends,0,id}'));
select is(tests.signals(), 'hidden', 'the hidden group is closed');

-- Who may listen. ---------------------------------------------------------------------------------------

reset role;
select policies_are('realtime', 'messages', array['changes in my groups'], 'there is one policy for messages');
select policy_cmd_is('realtime', 'messages', 'changes in my groups', 'select', 'for listening, so nobody can send');
select policy_roles_are('realtime', 'messages', 'changes in my groups', array['authenticated'], 'when signed in');
insert into realtime.messages (topic, extension, event, private)
values ('group:60000000-0000-4000-8000-000000000003', 'broadcast', 'changed', true),
  ('group:60000000-0000-4000-8000-000000000003', 'presence', 'changed', true);

select tests.login(:'ben');
select ok(tests.may_listen('group:60000000-0000-4000-8000-000000000003'), 'a member may listen');
select ok(
  not tests.may_listen('group:60000000-0000-4000-8000-000000000003', 'presence'), 'but not see who else is there'
);
select ok(not tests.may_listen(topic), format('no topic: "%s"', topic))
from unnest(array[
  '', 'group:', 'group', 'groups', '60000000-0000-4000-8000-000000000003',
  'group:60000000-0000-4000-8000-00000000000', 'group:60000000-0000-4000-8000-000000000003 ',
  'group:{60000000-0000-4000-8000-000000000003}', 'GROUP:60000000-0000-4000-8000-000000000003',
  'group:61000000-0000-4000-8000-000000000000'
]) as topic;
select throws_ok(
  $$ insert into realtime.messages (topic, extension, event, private)
    values ('group:60000000-0000-4000-8000-000000000003', 'broadcast', 'changed', true) $$,
  '42501', 'new row violates row-level security policy for table "messages"', 'a member cannot send'
);

select tests.login(:'cleo');
select ok(not tests.may_listen('group:60000000-0000-4000-8000-000000000003'), 'a stranger may not listen');
reset role;
update public.group_members set deleted_at = now() where user_id = :'ben';
select tests.login(:'ben');
select ok(not tests.may_listen('group:60000000-0000-4000-8000-000000000003'), 'nor somebody who left');
reset role;
update public.profiles set status = 'disabled' where id = :'ana';
select tests.login(:'ana');
select ok(not tests.may_listen('group:60000000-0000-4000-8000-000000000003'), 'nor a disabled account');
select tests.login_anon();
select set_config('realtime.topic', 'group:60000000-0000-4000-8000-000000000003', true);
select is_empty('select from realtime.messages', 'nor somebody who is not signed in');

select * from finish();
rollback;
