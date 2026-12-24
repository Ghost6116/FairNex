-- The daily cleaning: what is deleted for good, and what must stay. A test has only one session, so it cannot check
-- that the jobs skip rows in use.
begin;
\ir support/helpers.psql
select plan(50);

select tests.create_user('ana@example.com', 'Ana Silva', 'a11a0000-0000-4000-8000-000000000001') as ana \gset
select tests.create_user('ben@example.com', 'Ben Roth', 'b0b00000-0000-4000-8000-000000000002') as ben \gset
select tests.create_user('cleo@example.com', 'Cleo Marin', 'c1e00000-0000-4000-8000-000000000009') as cleo \gset
select tests.create_user('dan@example.com', 'Dan', 'da000000-0000-4000-8000-000000000004') as dan \gset
select tests.create_user('eve@example.com', 'Eve', 'e0e00000-0000-4000-8000-000000000005') as eve \gset

-- Every group in these tests has a number, and its id says which.
create function tests.group_id(p_number int) returns uuid language sql immutable
as $$ select ('60000000-0000-4000-8000-' || lpad(p_number::text, 12, '0'))::uuid $$;
-- A group of the signed-in user with one expense for two people, a payment and its undo.
create function tests.fill_group(p_number int) returns void language plpgsql
as $$
declare
  v_group_id uuid := tests.group_id(p_number);
  v_me uuid := extensions.uuid_generate_v5(v_group_id, auth.uid()::text);
  v_tom uuid := gen_random_uuid();
  v_expense_id uuid := gen_random_uuid();
  v_payment_id uuid := gen_random_uuid();
begin
  perform tests.write('save_group', jsonb_build_object('id', v_group_id, 'name', 'Group ' || p_number, 'type', 'trip',
    'default_currency', 'EUR'));
  perform tests.write('save_group_member',
    jsonb_build_object('group_id', v_group_id, 'id', v_tom, 'placeholder_name', 'Tom'));
  perform tests.write('save_expense', jsonb_build_object('id', v_expense_id, 'group_id', v_group_id,
    'description', 'Dinner', 'total_minor', 300, 'currency', 'EUR', 'split_method', 'itemized',
    'expense_date', '2026-12-20', 'payers', jsonb_build_array(jsonb_build_object('member_id', v_me, 'paid_minor', 300)),
    'splits', jsonb_build_array(
      jsonb_build_object('member_id', v_me, 'owed_minor', 100, 'weight', null),
      jsonb_build_object('member_id', v_tom, 'owed_minor', 200, 'weight', null)),
    'items', jsonb_build_array(
      jsonb_build_object('label', 'Soup', 'amount_minor', 300, 'member_ids', jsonb_build_array(v_me, v_tom)))));
  perform tests.write('add_settlement', jsonb_build_object('id', v_payment_id, 'group_id', v_group_id,
    'from_member', v_tom, 'to_member', v_me, 'amount_minor', 50, 'currency', 'EUR', 'method', 'cash',
    'settled_on', '2026-12-21'));
  perform tests.write('add_settlement', jsonb_build_object('group_id', v_group_id, 'reverses_id', v_payment_id,
    'id', extensions.uuid_generate_v5(v_payment_id, 'reversal')));
end
$$;
create function tests.request(p_from uuid, p_email text) returns uuid language sql security definer
as $$ select id from public.friendships where user_id = p_from and invited_email = p_email $$;
grant execute on all functions in schema tests to authenticated;

-- How many rows a group has in every table, without empty tables. Null when nothing is left.
create function tests.rows_of(p_group_id uuid) returns text language plpgsql
as $$
declare
  v_table text;
  v_count bigint;
  v_found text;
begin
  for v_table in
    select c.oid::regclass::text from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attname = 'group_id'
    where c.relnamespace = 'public'::regnamespace and c.relkind = 'r'
    order by 1
  loop
    execute format('select count(*) from %s where group_id = $1', v_table) into v_count using p_group_id;
    if v_count > 0 then
      v_found := concat_ws(' ', v_found, replace(v_table, 'public.', '') || ':' || v_count);
    end if;
  end loop;
  return concat_ws(' ', (select 'group' from public.groups where id = p_group_id), v_found);
end
$$;
-- The numbers of the groups that are left.
create function tests.groups_left() returns text language sql
as $$
  select string_agg(n::text, ' ' order by n) from generate_series(1, 20) as n
  where exists (select from public.groups where id = tests.group_id(n))
$$;
-- Two people become friends. Only as postgres. Returns the id of the friendship.
create function tests.befriend(p_one uuid, p_other uuid) returns uuid language plpgsql
as $$
declare
  v_email text := (select email from auth.users where id = p_other);
  v_id uuid;
begin
  perform tests.login(p_one);
  perform tests.write('request_friend', jsonb_build_object('email', v_email));
  v_id := tests.request(p_one, v_email);
  perform tests.login(p_other);
  perform tests.write('answer_friend_request', jsonb_build_object('id', v_id, 'accept', true));
  perform set_config('role', 'none', true);
  return v_id;
end
$$;

-- All three jobs of a night.
create function tests.clean_up() returns void language sql
as $$
  select private.clean_up_accounts();
  select private.clean_up_friendships();
  select private.clean_up_groups();
$$;

-- Groups, 90 days after they were deleted. ------------------------------------------------------------------

-- Ana deletes 1, 2 and 3 and keeps 4. She leaves 5, in which nobody else has an account.
select tests.login(:'ana');
select tests.fill_group(n) from generate_series(1, 4) as n;
select tests.write('save_group', jsonb_build_object('id', tests.group_id(5), 'name', 'Group 5', 'type', 'trip',
  'default_currency', 'EUR'));
select tests.write('remove_group_member', jsonb_build_object('group_id', tests.group_id(5),
  'id', extensions.uuid_generate_v5(tests.group_id(5), :'ana')));
select tests.write('delete_group', jsonb_build_object('group_id', tests.group_id(n))) from generate_series(1, 3) as n;
reset role;
insert into public.comments (id, expense_id, group_id, author_id, body, rev)
select gen_random_uuid(), id, group_id, :'ana', 'Yummy', 1 from public.expenses;
select tests.rows_of(tests.group_id(4)) as full_group \gset
select is(
  :'full_group'::text,
  'group activity_log:5 comments:1 expense_item_members:2 expense_items:1 expense_payers:1 expense_splits:2 '
  'expenses:1 group_members:2 settlements:2',
  'a group in this test has rows in every table'
);
update public.groups set deleted_at = now() - age
from (values (1, interval '91 days'), (2, interval '89 days'), (3, interval '90 days 1 minute'),
  (5, interval '91 days')) as ages (n, age)
where id = tests.group_id(n);

select tests.clean_up();
set constraints all immediate; set constraints all deferred;
select is(tests.groups_left(), '2 4', 'groups are gone 90 days after they were deleted, not earlier');
select is(tests.rows_of(tests.group_id(1)), '', 'with everything in them');
select is(
  tests.rows_of(tests.group_id(4)), :'full_group', 'nothing is missing in a group that was not deleted'
);
select is(
  replace(tests.rows_of(tests.group_id(2)), 'activity_log:6', 'activity_log:5'), :'full_group',
  'nor in one that was deleted 89 days ago'
);

-- A phone that was offline for months does not know that.
select tests.login(:'ana');
select is(
  (api.sync_overview() -> 'groups') @> jsonb_build_array(jsonb_build_object('id', tests.group_id(1))), false,
  'the group is in no list, so the app removes it'
);
select is(api.sync_group(tests.group_id(1)), null, 'and gives no answer');
select throws_ok(
  format('select tests.write(%L, %L)', function, payload), 'PT403', 'not_a_member', 'its changes are refused: ' || what
)
from (values
  ('save_group', jsonb_build_object('id', tests.group_id(1), 'name', 'New name'), 'another name'),
  ('save_group', jsonb_build_object('id', tests.group_id(1), 'name', 'Group 1', 'type', 'trip',
    'default_currency', 'EUR'), 'the whole group, as if it were a new one'),
  ('save_group_member', jsonb_build_object('group_id', tests.group_id(1), 'id', gen_random_uuid(),
    'placeholder_name', 'Tom'), 'a member'),
  ('save_expense', jsonb_build_object('group_id', tests.group_id(1), 'id', gen_random_uuid()), 'an expense'),
  ('add_settlement', jsonb_build_object('group_id', tests.group_id(1), 'id', gen_random_uuid()), 'a payment'),
  ('delete_group', jsonb_build_object('group_id', tests.group_id(1)), 'deleting it again')
) as late (function, payload, what);
select tests.login(:'ben');
select throws_ok(
  format('select tests.write(%L, %L)', 'save_group', jsonb_build_object('id', tests.group_id(1), 'name', 'Ben''s',
    'type', 'trip', 'default_currency', 'EUR')),
  'PT403', 'not_a_member', 'somebody else gets the same answer, as for every group of other people'
);

-- Small steps. ----------------------------------------------------------------------------------------------

reset role;
insert into public.expenses (id, group_id, description, total_minor, currency, split_method, expense_date, created_by,
  updated_by, rev, deleted_at)
select gen_random_uuid(), tests.group_id(2), 'Old', 100, 'EUR', 'equal', '2026-12-20', :'ana', :'ana', 9, now()
from generate_series(1, 2);
insert into public.expense_payers (expense_id, group_id, member_id, paid_minor)
select e.id, e.group_id, private.member_id(e.group_id, :'ana'), 100 from public.expenses e where e.description = 'Old';
insert into public.expense_splits (expense_id, group_id, member_id, owed_minor)
select e.id, e.group_id, private.member_id(e.group_id, :'ana'), 100 from public.expenses e where e.description = 'Old';
set constraints all immediate; set constraints all deferred;
update public.groups set deleted_at = now() - interval '91 days' where id = tests.group_id(2);
create function tests.count_left() returns text language sql
as $$
  select concat_ws(' ', (select count(*) from public.expenses where group_id = tests.group_id(2)),
    (select count(*) from public.settlements where group_id = tests.group_id(2)),
    (select count(*) from public.activity_log where group_id = tests.group_id(2)),
    (select count(*) from public.group_members where group_id = tests.group_id(2)))
$$;
select count(*) as log_rows from public.activity_log where group_id = tests.group_id(2) \gset
select private.clean_up_groups(1, 1);
select is(
  tests.count_left(), concat_ws(' ', 2, 1, :log_rows - 1, 2), 'one run deletes no more than it should of each kind'
);
select private.clean_up_groups(1, 1) from generate_series(1, 10);
set constraints all immediate; set constraints all deferred;
select is(tests.rows_of(tests.group_id(2)), '', 'after some more runs all of it is gone');
select tests.clean_up();
select is(tests.groups_left(), '4', 'another run finds nothing');

-- Two old groups: 14 with 200 expenses, more than all runs here can delete, and 15 with one.
select tests.login(:'ana');
select tests.fill_group(14), tests.fill_group(15);
reset role;
insert into public.expenses (id, group_id, description, total_minor, currency, split_method, expense_date, created_by,
  updated_by, rev, deleted_at)
select gen_random_uuid(), tests.group_id(14), 'Old', 100, 'EUR', 'equal', '2026-12-20', :'ana', :'ana', 9, now()
from generate_series(1, 200);
insert into public.expense_payers (expense_id, group_id, member_id, paid_minor)
select e.id, e.group_id, private.member_id(e.group_id, :'ana'), 100 from public.expenses e where e.description = 'Old';
insert into public.expense_splits (expense_id, group_id, member_id, owed_minor)
select e.id, e.group_id, private.member_id(e.group_id, :'ana'), 100 from public.expenses e where e.description = 'Old';
set constraints all immediate; set constraints all deferred;
update public.groups set deleted_at = now() - interval '91 days' where id in (tests.group_id(14), tests.group_id(15));
select private.clean_up_groups(2, 1);
select is(
  (select count(*) from public.expenses where group_id in (tests.group_id(14), tests.group_id(15))), 200::bigint,
  'expenses have a limit of their own, for all groups together'
);
select private.clean_up_groups(1) from generate_series(1, 60);
select is(tests.groups_left(), '4 14', 'a very large group does not hold up the others');
select ok(
  (select count(*) from public.expenses where group_id = tests.group_id(14)) between 1 and 199,
  'it gets smaller at the same time'
);
select private.clean_up_groups();
select private.clean_up_groups();
set constraints all immediate; set constraints all deferred;
select is(tests.groups_left(), '4', 'and is gone in the end');

-- Groups of deleted accounts. ----------------------------------------------------------------------------------

select tests.befriend(:'ana', :'dan') as ana_dan \gset
select tests.befriend(:'ben', :'dan') as ben_dan \gset
select tests.befriend(:'eve', :'dan') as eve_dan \gset
select tests.befriend(:'ana', :'ben') as ana_ben \gset
select private.direct_group_id(:'ana', :'dan') as hidden_ana_dan,
  private.direct_group_id(:'ben', :'dan') as hidden_ben_dan,
  private.direct_group_id(:'eve', :'dan') as hidden_eve_dan,
  private.direct_group_id(:'ana', :'ben') as hidden_ana_ben \gset

-- 6: only Dan and a placeholder. 7: Ana too. 8: Ana has left. 9: Cleo, whose account is disabled. 10: like 7, but Dan
-- deleted it yesterday. 11: Dan and Eve. 12: Dan has left, Eve stays. 13: Dan has left, Ana stays.
select tests.login(:'dan');
select tests.fill_group(n) from generate_series(6, 13) as n;
reset role;
select tests.add_member(tests.group_id(n), person)
from (values (7, :'ana'::uuid), (8, :'ana'), (9, :'cleo'), (10, :'ana'), (11, :'eve'), (12, :'eve'), (13, :'ana'))
  as people (n, person);
update public.group_members set deleted_at = now(), role = 'member'
where (group_id, user_id) in ((tests.group_id(8), :'ana'), (tests.group_id(12), :'dan'), (tests.group_id(13), :'dan'));
update public.groups set deleted_at = now() - interval '1 day' where id = tests.group_id(10);
update public.profiles set status = 'disabled' where id = :'cleo';
insert into public.settlements (id, group_id, from_member, to_member, amount_minor, currency, method, settled_on,
  created_by, rev)
select gen_random_uuid(), :'hidden_ana_ben', private.member_id(:'hidden_ana_ben', one),
  private.member_id(:'hidden_ana_ben', other), 500, 'EUR', 'cash', '2026-12-20', one, 2
from (values (:'ana'::uuid, :'ben'::uuid), (:'ben', :'ana')) as people (one, other);
-- Ben and Dan are no friends any more, and neither are Ana and Ben since last year.
select tests.login(:'dan');
select tests.write('remove_friend', jsonb_build_object('id', :'ben_dan'));
select tests.login(:'ana');
select tests.write('remove_friend', jsonb_build_object('id', :'ana_ben'));
reset role;
update public.groups set deleted_at = now() - interval '400 days' where id = :'hidden_ana_ben';
update public.friendships set created_at = now() - interval '800 days', deleted_at = now() - interval '400 days'
where id = :'ana_ben';

select tests.clean_up();
select is(
  tests.groups_left(), '4 6 7 8 9 10 11 12 13', 'as long as all accounts exist, nothing is deleted'
);
select is(
  (select count(*) from public.groups
    where id in (:'hidden_ana_dan', :'hidden_ben_dan', :'hidden_eve_dan', :'hidden_ana_ben')),
  4::bigint, 'also no hidden group, however old'
);

delete from auth.users where id = :'dan';
select tests.clean_up();
set constraints all immediate; set constraints all deferred;
select is(
  tests.groups_left(), '4 7 9 10 11 12 13',
  'a deleted account takes the groups along that nobody else can open: 6 and 8'
);
select is(tests.rows_of(tests.group_id(6)) || tests.rows_of(tests.group_id(8)), '', 'with everything in them');
select isnt(tests.rows_of(tests.group_id(7)), '', 'Ana still has the group with him');
select results_eq(
  format('select status, display_name from public.profiles where id = %L', :'dan'),
  $$ values ('deleted', null::text) $$, 'so his empty profile stays'
);
select tests.login(:'ana');
select is(
  (select jsonb_agg(created_by) from jsonb_to_recordset(api.sync_group(tests.group_id(7)) -> 'expenses')
    as e (created_by uuid)),
  jsonb_build_array(:'dan'), 'and his expense is there for her'
);
select is(
  api.sync_group(:'hidden_ana_dan') #>> '{group,type}', 'direct', 'she can still settle up with him in the hidden group'
);
reset role;
select is(
  (select count(*) from public.groups where id = :'hidden_ben_dan'), 0::bigint,
  'the closed hidden group with him is gone: it can never open again'
);
select is(
  (select count(*) from public.friendships where :'dan' in (user_id, friend_id)), 0::bigint,
  'and so are all his friendships'
);
select is(
  (select count(*) from public.friendships where id = :'ana_ben'), 1::bigint, 'those of others are not'
);

delete from auth.users where id = :'eve';
select tests.clean_up();
set constraints all immediate; set constraints all deferred;
select is(
  tests.groups_left(), '4 7 9 10 13', 'when the last person deletes the account too, 11 and 12 are gone'
);
select is(
  (select count(*) from public.groups where id = :'hidden_eve_dan'), 0::bigint, 'and so is their hidden group'
);
update public.groups set deleted_at = now() - interval '91 days' where id = tests.group_id(10);
select tests.clean_up();
select is(tests.groups_left(), '4 7 9 13', 'a deleted group with others in it had its 90 days');
select is(
  (select array_agg(id order by id) from private.removed_groups where id::text like '60000000%'),
  (select array_agg(tests.group_id(n) order by n) from unnest(array[1, 2, 3, 5, 6, 8, 10, 11, 12, 14, 15]) as n),
  'the ids of all these groups are remembered'
);
select is(
  (select count(*) from private.removed_groups where uuid_extract_version(id) <> 4), 0::bigint,
  'but not those of hidden groups, because they come from two accounts'
);

-- Ana and Ben become friends again after more than a year.
select isnt(tests.befriend(:'ben', :'ana'), null, 'two people become friends again after more than a year');
select is(
  tests.rows_of(:'hidden_ana_ben'), 'group activity_log:2 group_members:2 settlements:2',
  'and get their hidden group back with its history'
);

-- Friend requests. ----------------------------------------------------------------------------------------------

delete from public.friendships where :'ana' in (user_id, friend_id);
update public.profiles set status = 'active' where id = :'cleo';
select tests.login(:'ana');
select tests.write('request_friend', jsonb_build_object('email', email))
from unnest(array['ben@example.com', 'cleo@example.com', 'nobody@example.com', 'young@example.com',
  'withdrawn@example.com']) as email;
select tests.write('remove_friend', jsonb_build_object('id', tests.request(:'ana', 'withdrawn@example.com')));
select tests.request(:'ana', 'cleo@example.com') as ana_cleo,
  tests.request(:'ana', 'ben@example.com') as ana_ben2 \gset
select tests.login(:'cleo');
select tests.write('answer_friend_request', jsonb_build_object('id', :'ana_cleo', 'accept', false));
reset role;
update public.friendships set created_at = now() - case
  when invited_email = 'young@example.com' then interval '89 days' else interval '91 days' end
where user_id = :'ana';
select tests.clean_up();
select tests.login(:'ana');
select is(
  (select string_agg(r ->> 'email', ' ') from jsonb_array_elements(api.sync_overview() -> 'outgoing_requests') as r),
  'young@example.com',
  'after 90 days a request is gone, all the same whether the address has an account and whether it was declined'
);
reset role;
select is(
  (select count(*) from public.friendships where user_id = :'ana'), 1::bigint, 'and so is one that was withdrawn'
);
select tests.login(:'ben');
select is(jsonb_array_length(api.sync_overview() -> 'incoming_requests'), 0, 'the other person does not see it either');
select is(
  tests.write('answer_friend_request', jsonb_build_object('id', :'ana_ben2', 'accept', true)) ->> 'status', 'gone',
  'a late answer finds nothing'
);
select tests.login(:'ana');
select is(
  tests.write('remove_friend', jsonb_build_object('id', :'ana_ben2')) ->> 'status', 'gone', 'nor does "Withdraw"'
);
select tests.write('request_friend', jsonb_build_object('email', email))
from unnest(array['ben@example.com', 'cleo@example.com']) as email;
select tests.login(:'ben');
select is(jsonb_array_length(api.sync_overview() -> 'incoming_requests'), 1, 'she can ask again');
select tests.login(:'cleo');
select is(
  jsonb_array_length(api.sync_overview() -> 'incoming_requests'), 0, 'somebody who declined still does not see it'
);

-- Accounts that never confirmed their address. ----------------------------------------------------------------------

reset role;
insert into auth.users (id, email, created_at, confirmation_sent_at, email_confirmed_at, last_sign_in_at)
select gen_random_uuid(), email || '@example.org', now() - age, now() - code, now() - confirmed, now() - signed_in
from (values
  ('old', interval '31 days', interval '31 days', null::interval, null::interval),
  ('old-without-code', interval '31 days', null, null, null),
  ('young', interval '29 days', interval '29 days', null, null),
  ('code-just-sent', interval '31 days', interval '5 minutes', null, null),
  ('confirmed', interval '31 days', interval '31 days', interval '31 days', null),
  ('signed-in', interval '31 days', interval '31 days', null, interval '31 days')
) as accounts (email, age, code, confirmed, signed_in);
select id as old_account from auth.users where email = 'old@example.org' \gset
select tests.clean_up();
select set_eq(
  $$ select email::text from auth.users where email like '%@example.org' $$,
  array['young@example.org', 'code-just-sent@example.org', 'confirmed@example.org', 'signed-in@example.org'],
  'only accounts older than 30 days that were never confirmed are gone, and not while a code is on its way'
);
select is(
  (select status from public.profiles where id = :'old_account'), 'deleted', 'their profiles are marked as deleted'
);
select is(
  (select count(*) from auth.users where id in (:'ana', :'ben', :'cleo')), 3::bigint, 'nobody else is touched'
);

-- The jobs. ---------------------------------------------------------------------------------------------------------

select results_eq(
  $$ select jobname::text, command, username::text, active from cron.job where jobname <> 'purge-sync-log' order by 1 $$,
  $$
    values ('clean-up-accounts', 'select private.clean_up_accounts()', 'postgres', true),
      ('clean-up-friendships', 'select private.clean_up_friendships()', 'postgres', true),
      ('clean-up-groups', 'select private.clean_up_groups()', 'postgres', true)
  $$,
  'three scheduled jobs do this every night. Each is a transaction of its own, so none can undo the others'
);

select * from finish();
rollback;
