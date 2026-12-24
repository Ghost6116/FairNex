-- save_expense: what it takes, what it refuses with which error, and what it stores. The steps that every write
-- takes are tested in write_path.test.sql.
begin;
\ir support/helpers.psql
select plan(320);

select tests.create_user('ana@example.com', 'Ana Silva', 'a11a0000-0000-4000-8000-000000000001') as ana \gset
select tests.create_user('ben@example.com', 'Ben Roth', 'b0b00000-0000-4000-8000-000000000002') as ben \gset
select tests.create_user('cleo@example.com', 'Cleo Marin') as cleo \gset
\set trip 60000000-0000-4000-8000-000000000003
\set dinner e0e00000-0000-4000-8000-000000000004
\set lunch e0e00000-0000-4000-8000-000000000006
\set tom 70000000-0000-4000-8000-000000000001

-- The people of the trip: Ana, Ben and Tom, who has no account. Eve is in another group.
create function tests.person(p_name text) returns uuid language sql
as $$
  select case p_name
    when 'Ana' then 'd5089821-ec6e-5ec3-a97c-3512e2c1324b'
    when 'Ben' then '3cd922ad-efeb-5cb7-ab1e-266b5834763a'
    when 'Tom' then '70000000-0000-4000-8000-000000000001'
    when 'Eve' then '70000000-0000-4000-8000-000000000003'
    when 'nobody' then '70000000-0000-4000-8000-000000000009'
  end::uuid
$$;
-- Parts of a payload: tests.paid('{"Ana": 3000}'), tests.owed('{"Ana": 1500, "Ben": 1500}') and, with what each
-- person typed, tests.owed('{"Ana": [2000, 2], "Ben": [1000, 1]}').
create function tests.paid(p jsonb) returns jsonb language sql
as $$
  select jsonb_build_object('payers', jsonb_agg(jsonb_build_object('member_id', tests.person(key),
    'paid_minor', value)))
  from jsonb_each(p)
$$;
create function tests.owed(p jsonb) returns jsonb language sql
as $$
  select jsonb_build_object('splits', jsonb_agg(jsonb_build_object('member_id', tests.person(key),
    'owed_minor', case jsonb_typeof(value) when 'array' then value -> 0 else value end,
    'weight', case jsonb_typeof(value) when 'array' then value -> 1 else 'null' end)))
  from jsonb_each(p)
$$;
-- tests.items('[["Fish", 700, "Ana"], ["Water", 300, "Ana", "Ben"]]')
create function tests.items(p jsonb) returns jsonb language sql
as $$
  select jsonb_build_object('split_method', 'itemized', 'items', jsonb_agg(jsonb_build_object(
    'label', item -> 0, 'amount_minor', item -> 1, 'member_ids', (
      select coalesce(jsonb_agg(tests.person(name)), '[]') from jsonb_array_elements_text(item - 0 - 0) as name
    )) order by n))
  from jsonb_array_elements(p) with ordinality as items (item, n)
$$;
-- Saves an expense of the trip: by default the dinner that Ana paid for Ben and herself, with these changes.
create function tests.payload(p_changes jsonb) returns jsonb language sql
as $$
  select '{"id": "e0e00000-0000-4000-8000-000000000004", "group_id": "60000000-0000-4000-8000-000000000003",
    "description": "Dinner", "total_minor": 3000, "currency": "EUR", "split_method": "equal",
    "expense_date": "2026-12-20", "items": []}'
    || tests.paid('{"Ana": 3000}') || tests.owed('{"Ana": 1500, "Ben": 1500}') || p_changes
$$;
create function tests.save(p_changes jsonb default '{}') returns jsonb language sql
as $$ select tests.write('save_expense', tests.payload(p_changes)) $$;
-- Sends only these keys for the dinner.
create function tests.change(p jsonb) returns jsonb language sql
as $$
  select tests.write('save_expense', '{"id": "e0e00000-0000-4000-8000-000000000004",
    "group_id": "60000000-0000-4000-8000-000000000003"}' || p)
$$;
-- Sends only these keys for one of the expenses with Tom.
create function tests.with_tom(p_number int, p jsonb) returns jsonb language sql
as $$
  select tests.write('save_expense', p || jsonb_build_object('group_id', '60000000-0000-4000-8000-000000000003',
    'id', 'e2000000-0000-4000-8000-00000000000' || p_number))
$$;
-- An expense with that many payers, splits and items.
create function tests.crowd(p_payers int, p_splits int, p_items int) returns jsonb language sql
as $$
  with people as (
    select n, format('72000000-0000-4000-8000-%s', lpad(n::text, 12, '0')) as id from generate_series(1, 101) as n
  )
  select tests.payload(jsonb_build_object(
    'id', 'e0e00000-0000-4000-8000-000000000008', 'total_minor', 101, 'split_method', 'itemized',
    'payers', (select jsonb_agg(jsonb_build_object('member_id', id,
      'paid_minor', case n when 1 then 102 - p_payers else 1 end)) from people where n <= p_payers),
    'splits', (select jsonb_agg(jsonb_build_object('member_id', id, 'weight', null,
      'owed_minor', case n when 1 then 102 - p_splits else 1 end)) from people where n <= p_splits),
    'items', (select jsonb_agg(jsonb_build_object('label', repeat('x', 100), 'amount_minor', 1, 'member_ids',
        case item when 1 then (select jsonb_agg(id) from people where n <= p_splits)
        else '["72000000-0000-4000-8000-000000000001"]' end) order by item)
      from generate_series(1, p_items) as item)
  ))
$$;
-- What the signed-in user gets for every kind of write.
create function tests.refused(p_key text, p_who text) returns setof text language sql
as $$
  select throws_ok(format('select tests.save(%L)', payload), 'PT403', p_key, format('%s cannot %s', p_who, what))
  from (values
    ('{"id": "e0e00000-0000-4000-8000-000000000009"}', 'add an expense'),
    ('{"id": "e0e00000-0000-4000-8000-000000000007", "description": "Eve was here"}', 'change one'),
    ('{"id": "e0e00000-0000-4000-8000-000000000007", "deleted": true}', 'delete one'),
    ('{"id": "e0e00000-0000-4000-8000-000000000007", "total_minor": -1}', 'find out more with nonsense')
  ) as writes (payload, what)
$$;
-- An expense as the signed-in user gets it, without the ids and the times.
create function tests.expense(p_id uuid default 'e0e00000-0000-4000-8000-000000000004') returns jsonb language sql
as $$
  select e - array['id', 'created_by', 'updated_by', 'created_at', 'updated_at', 'payers', 'splits', 'items']
  from jsonb_array_elements(api.sync_group('60000000-0000-4000-8000-000000000003') -> 'expenses') as e
  where (e ->> 'id')::uuid = p_id
$$;
-- Who paid, who owes with which weight, and the items, like "Ana 3000 | Ana 1500, Ben 1500 | Fish 700 Ana".
create function tests.parts(p_id uuid default 'e0e00000-0000-4000-8000-000000000004') returns text language sql
as $$
  with people as (select tests.person(name) as id, name from unnest(array['Ana', 'Ben', 'Tom']) as name)
  select concat_ws(' | ',
    (select string_agg(concat_ws(' ', name, paid_minor), ', ' order by name)
      from public.expense_payers join people on id = member_id where expense_id = p_id),
    (select string_agg(concat_ws(' ', name, owed_minor, weight), ', ' order by name)
      from public.expense_splits join people on id = member_id where expense_id = p_id),
    (select string_agg(concat_ws(' ', label, amount_minor, (
        select string_agg(name, ' ' order by name) from public.expense_item_members im
        join people on id = im.member_id where im.expense_id = i.expense_id and im.position = i.position
      )), ', ' order by position)
      from public.expense_items i where expense_id = p_id)
  )
$$;
create function tests.group_rev() returns bigint language sql
as $$ select rev from public.groups where id = '60000000-0000-4000-8000-000000000003' $$;
-- While this is on, any write to an expense or a group is an error of its own. A refused request must not get that
-- far.
create function tests.forbid_writes(p_on boolean) returns text language sql
as $$ select set_config('tests.forbid_writes', p_on::text, true) $$;
create function tests.check_forbidden() returns trigger language plpgsql
as $$
begin
  if current_setting('tests.forbid_writes', true) = 'true' then
    raise exception 'written before the last check: %', tg_table_name;
  end if;
  return null;
end
$$;
select format('create trigger forbid_writes before insert or update or delete on public.%I
  for each statement execute function tests.check_forbidden()', name)
from unnest(array['groups', 'expenses', 'expense_payers', 'expense_splits', 'expense_items', 'expense_item_members'])
  as name \gexec
-- How many writes of the day one request counts as.
create function tests.writes_today() returns int language sql security definer
as $$ select writes from private.daily_writes where user_id = auth.uid() $$;
create function tests.price(p jsonb) returns int language plpgsql
as $$
declare
  v_before int := tests.writes_today();
begin
  perform tests.write('save_expense', p);
  return tests.writes_today() - v_before;
end
$$;
grant execute on all functions in schema tests to authenticated;

select tests.login(:'ana');
select tests.write('save_group', '{"id": "60000000-0000-4000-8000-000000000003", "name": "Lisbon Trip",
  "type": "trip", "default_currency": "EUR"}');
select tests.write('save_group_member', '{"group_id": "60000000-0000-4000-8000-000000000003",
  "id": "70000000-0000-4000-8000-000000000001", "placeholder_name": "Tom"}');
select tests.write('save_group', '{"id": "61000000-0000-4000-8000-000000000000", "name": "Home",
  "type": "home", "default_currency": "USD"}');
select tests.write('save_group_member', '{"group_id": "61000000-0000-4000-8000-000000000000",
  "id": "70000000-0000-4000-8000-000000000003", "placeholder_name": "Eve"}');
reset role;
select tests.add_member(:'trip', :'ben');

-- A new expense. --------------------------------------------------------------------------------------

select tests.login(:'ana');
select is(
  tests.save('{"description": " Dinner 😀 "}'), '{"status": "ok", "rev": 4}',
  'a new expense gets the next number of the group'
);
select is(
  tests.expense(),
  '{"description": "Dinner 😀", "total_minor": 3000, "currency": "EUR", "split_method": "equal",
    "expense_date": "2026-12-20", "deleted_at": null, "rev": 4}',
  'it is stored as sent, without spaces around the text'
);
select is(tests.parts(), 'Ana 3000 | Ana 1500, Ben 1500', 'with its payer and its splits');
select is(tests.group_rev(), 4::bigint, 'the group has the same number');
select results_eq(
  'select created_by, updated_by, created_at, updated_at from public.expenses',
  format('values (%L::uuid, %1$L::uuid, now(), now())', :'ana'), 'the server sets who and when'
);

-- Every method, each time as a new expense.
select tests.write('save_expense', tests.payload(change || jsonb_build_object('id', id)))
from (values
  ('e1000000-0000-4000-8000-000000000001', '{"split_method": "exact"}' || tests.owed('{"Ana": 3000, "Ben": 0}')),
  ('e1000000-0000-4000-8000-000000000002',
    '{"split_method": "percent"}' || tests.owed('{"Ana": [1000, 3333], "Ben": [2000, 6667], "Tom": [0, 0]}')),
  ('e1000000-0000-4000-8000-000000000003',
    '{"split_method": "shares"}' || tests.owed('{"Ana": [3000, 1000000], "Ben": [0, 0]}')),
  ('e1000000-0000-4000-8000-000000000004',
    '{"split_method": "adjustment"}' || tests.owed('{"Ana": [3000, 3000], "Ben": [0, 0]}')),
  ('e1000000-0000-4000-8000-000000000005',
    '{"split_method": "adjustment"}' || tests.owed('{"Ana": [1250, -500], "Ben": [1750, 0]}')),
  ('e1000000-0000-4000-8000-000000000006', tests.items('[["Fish", 700, "Ana"], [" Water ", 300, "Ben", "Ana"]]')
    || tests.paid('{"Tom": 1, "Ben": 2999, "Ana": 0}')),
  ('e1000000-0000-4000-8000-000000000007', '{"total_minor": 1000000000000}'
    || tests.paid('{"Tom": 1000000000000}') || tests.owed('{"Ana": 1000000000000}'))
) as expenses (id, change);
select results_eq(
  $$
    select split_method, tests.parts(id) from public.expenses where id::text like 'e1%' order by id
  $$,
  $$ values
    ('exact', 'Ana 3000 | Ana 3000, Ben 0'),
    ('percent', 'Ana 3000 | Ana 1000 3333, Ben 2000 6667, Tom 0 0'),
    ('shares', 'Ana 3000 | Ana 3000 1000000, Ben 0 0'),
    ('adjustment', 'Ana 3000 | Ana 3000 3000, Ben 0 0'),
    ('adjustment', 'Ana 3000 | Ana 1250 -500, Ben 1750 0'),
    ('itemized', 'Ana 0, Ben 2999, Tom 1 | Ana 1500, Ben 1500 | Fish 700 Ana, Water 300 Ana Ben'),
    ('equal', 'Tom 1000000000000 | Ana 1000000000000')
  $$,
  'every method, several payers, a payer who takes no part, and the largest amount'
);

-- What cannot be saved. Each payload is sent twice: as a new expense and as a change of the dinner. ------------

select tests.forbid_writes(true);
select throws_ok(
  format('select tests.save(%L)', payload
    || case target when 'a new expense' then '{"id": "e0e00000-0000-4000-8000-000000000009"}' else '{}' end::jsonb),
  'PT422', 'invalid_payload', format('refused in %s: %s', target, what)
)
from (
  select payload::jsonb, what from (values
    ('{"description": null}', 'no description'),
    ('{"description": "  "}', 'a description of spaces'),
    ('{"description": "Din\nner"}', 'a description with a line break'),
    ('{"description": "Dinner\u202e"}', 'a description that turns the direction of the text'),
    ('{"description": 5}', 'a number as the description'),
    ('{"total_minor": null}', 'no total'),
    ('{"total_minor": 0}', 'a total of 0'),
    ('{"total_minor": -3000}', 'a total below 0'),
    ('{"total_minor": 3000.5}', 'half a cent'),
    ('{"total_minor": "3000"}', 'a text as the total'),
    ('{"total_minor": 1000000000001}', 'a total above 10^12'),
    ('{"total_minor": 1e131071}', 'a total that is no bigint'),
    ('{"currency": null}', 'no currency'),
    ('{"currency": "eur"}', 'a currency in small letters'),
    ('{"currency": "XXX"}', 'a currency nobody can pay with'),
    ('{"split_method": null}', 'no method'),
    ('{"split_method": "Equal"}', 'an unknown method'),
    ('{"split_method": ["equal"]}', 'a list as the method'),
    ('{"expense_date": null}', 'no day'),
    ('{"expense_date": "2026-02-30"}', 'a day that does not exist'),
    ('{"expense_date": "today"}', 'today as a word'),
    ('{"expense_date": "infinity"}', 'the end of time'),
    ('{"expense_date": "2026-12-20T10:00:00Z"}', 'a time'),
    ('{"expense_date": "20261220"}', 'a day without hyphens'),
    ('{"expense_date": "1899-12-31"}', 'a day before 1900'),
    ('{"expense_date": "2200-01-01"}', 'a day after 2199'),
    ('{"expense_date": "٢٠٢٦-١٢-٢٠"}', 'a day in other digits'),
    ('{"expense_date": 20261220}', 'a number as the day'),
    ('{"payers": null}', 'null as the payers'),
    ('{"payers": []}', 'nobody who paid'),
    ('{"payers": {"d5089821-ec6e-5ec3-a97c-3512e2c1324b": 3000}}', 'an object as the payers'),
    ('{"payers": [null]}', 'null as a payer'),
    ('{"payers": [["member_id", "paid_minor"]]}', 'a list as a payer'),
    ('{"payers": [{"paid_minor": 3000}]}', 'a payer without a member'),
    ('{"payers": [{"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b"}]}', 'a payer without an amount'),
    ('{"payers": [{"member_id": "D5089821-EC6E-5EC3-A97C-3512E2C1324B", "paid_minor": 3000}]}',
      'a member id in capitals'),
    ('{"payers": [{"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "paid_minor": 3000, "rate": 1}]}',
      'a payer with an unknown key'),
    ('{"splits": null}', 'null as the splits'),
    ('{"splits": []}', 'nobody who takes part'),
    ('{"splits": [{"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "owed_minor": 3000}]}',
      'a split without the key for the weight'),
    ('{"splits": [{"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "owed_minor": 3000, "weight": null,
      "paid": true}]}', 'a split with an unknown key'),
    ('{"items": null}', 'null as the items'),
    ('{"items": {}}', 'an object as the items'),
    ('{"split_method": "itemized"}', 'split by items without items'),
    ('{"deleted": null}', 'null as the deletion'),
    ('{"deleted": "true"}', 'a text as the deletion'),
    ('{"created_by": "b0b00000-0000-4000-8000-000000000002"}', 'another author'),
    ('{"rev": 100}', 'a number'),
    ('{"deleted_at": null}', 'the time of the deletion'),
    ('{"category": "food"}', 'a key of a later phase')
  ) as texts (payload, what)
  union all
  values
    (jsonb_build_object('description', repeat('x', 201)), 'a description of 201 characters'),
    (tests.paid('{"Ana": 3001, "Ben": -1}'), 'a payer with less than 0'),
    (tests.paid('{"Ana": 2999.5, "Ben": 0.5}'), 'payers with half a cent'),
    (tests.paid('{"Ana": "3000"}'), 'a text as what was paid'),
    (tests.paid('{"Ana": 1000000000001}'), 'a payer above 10^12'),
    (jsonb_build_object('payers', (tests.paid('{"Ana": 1500}') -> 'payers')
      || (tests.paid('{"Ana": 1500}') -> 'payers')), 'the same payer twice'),
    (tests.owed('{"Ana": 3001, "Ben": -1}'), 'a split below 0'),
    (tests.owed('{"Ana": 1500.5, "Ben": 1499.5}'), 'splits with half a cent'),
    (tests.owed('{"Ana": null, "Ben": 3000}'), 'a split without an amount'),
    (jsonb_build_object('splits', (tests.owed('{"Ana": 1500}') -> 'splits')
      || (tests.owed('{"Ana": 1500}') -> 'splits')), 'the same person twice in the splits'),
    (tests.owed('{"Ana": [1500, 1], "Ben": [1500, 1]}'), 'weights for an equal split'),
    ('{"split_method": "exact"}' || tests.owed('{"Ana": [1500, 1500], "Ben": [1500, 1500]}'),
      'weights for exact amounts'),
    ('{"split_method": "percent"}', 'percent without weights'),
    ('{"split_method": "percent"}' || tests.owed('{"Ana": [1500, 5000], "Ben": [1500, 4999]}'),
      'percent that add up to 99.99'),
    ('{"split_method": "percent"}' || tests.owed('{"Ana": [1500, 10001], "Ben": [1500, -1]}'),
      'more than 100 percent and less than 0'),
    ('{"split_method": "percent"}' || tests.owed('{"Ana": [1500, 5000.5], "Ben": [1500, 4999.5]}'),
      'half a basis point'),
    ('{"split_method": "shares"}' || tests.owed('{"Ana": [1500, 0], "Ben": [1500, 0]}'), 'no shares at all'),
    ('{"split_method": "shares"}' || tests.owed('{"Ana": [1500, 2], "Ben": [1500, -1]}'), 'less than 0 shares'),
    ('{"split_method": "shares"}' || tests.owed('{"Ana": [1500, 1000001], "Ben": [1500, 1]}'),
      'more than a million shares'),
    ('{"split_method": "adjustment"}', 'adjustments without weights'),
    ('{"split_method": "adjustment"}' || tests.owed('{"Ana": [1500, 3001], "Ben": [1500, 0]}'),
      'adjustments above the total'),
    ('{"split_method": "adjustment"}' || tests.owed('{"Ana": [1500, -1000000000001], "Ben": [1500, 0]}'),
      'an adjustment below -10^12'),
    ('{"split_method": "adjustment"}' || tests.owed('{"Ana": [1500, 1000000000001], "Ben": [1500, -1000000000000]}'),
      'an adjustment above 10^12'),
    (tests.items('[["Fish", 700, "Ana", "Ben"]]') || '{"split_method": "equal"}', 'items for an equal split'),
    (tests.items('[["Fish", 700, "Ana", "Ben"]]') || tests.owed('{"Ana": [1500, 1], "Ben": [1500, 1]}'),
      'weights for a split by items'),
    (tests.items('[["", 700, "Ana", "Ben"]]'), 'an item without a label'),
    (tests.items(jsonb_build_array(jsonb_build_array(repeat('x', 101), 700, 'Ana', 'Ben'))),
      'a label of 101 characters'),
    (tests.items('[["Fish", 0, "Ana", "Ben"]]'), 'an item for nothing'),
    (tests.items('[["Fish", 7.5, "Ana", "Ben"]]'), 'an item with half a cent'),
    (tests.items('[["Fish", 700, "Ana", "Ben"], ["Water", 300]]'), 'an item of nobody'),
    (tests.items('[["Fish", 700, "Ana", "Ben", "Ana"]]'), 'an item with the same person twice'),
    (tests.items('[["Fish", 700, "Ana"]]'), 'somebody with a split and no item'),
    (tests.items('[["Fish", 700, "Ana", "Ben", "Tom"]]'), 'somebody with an item and no split'),
    ('{"split_method": "itemized", "items": [{"label": "Fish", "amount_minor": 700}]}', 'an item without people'),
    ('{"split_method": "itemized", "items": [{"label": "Fish", "amount_minor": 700, "member_ids": ["Ana", null]}]}',
      'an item with a name instead of an id'),
    ('{"split_method": "itemized", "items": [{"label": "Fish", "amount_minor": 700, "position": 1,
      "member_ids": ["d5089821-ec6e-5ec3-a97c-3512e2c1324b", "3cd922ad-efeb-5cb7-ab1e-266b5834763a"]}]}',
      'an item with its position')
) as bad (payload, what)
cross join unnest(array['a new expense', 'a change']) as target;

select throws_ok(
  format('select tests.write(%L, %L)', 'save_expense',
    tests.payload('{"id": "e0e00000-0000-4000-8000-000000000009"}') - key),
  'PT422', 'invalid_payload', format('refused in a new expense: %s is missing', key)
)
from unnest(array['id', 'group_id', 'description', 'total_minor', 'currency', 'split_method', 'expense_date',
  'payers', 'splits']) as key;
select throws_ok(
  format('select tests.write(%L, %L)', 'save_expense', tests.payload(
    tests.items('[["Fish", 700, "Ana", "Ben"]]') || '{"id": "e0e00000-0000-4000-8000-000000000009"}') - 'items'),
  'PT422', 'invalid_payload', 'refused in a new expense: split by items, and the items are missing'
);
select throws_ok(
  format('select tests.save(%L)', payload), 'PT422', 'invalid_payload', 'refused: ' || what
)
from (values
  ('{"id": "dinner"}', 'an id that is not one'),
  ('{"id": "11cd1c44-6d0c-5c5a-a5c0-0a3a7a5b0a11"}', 'an id that is not random'),
  ('{"id": "00000000-0000-0000-0000-000000000001"}', 'an id without a version'),
  ('{"group_id": 5}', 'a group that is not an id')
) as bad (payload, what);

-- Who pays and who takes part.
select throws_ok(
  format('select tests.save(%L)', payload), 'PT404', 'member_not_found', 'refused: ' || what
)
from (values
  (tests.paid('{"Eve": 3000}'), 'a payer from another group'),
  (tests.owed('{"Ana": 1500, "Eve": 1500}'), 'somebody from another group who takes part'),
  (tests.owed('{"Ana": 3000, "nobody": 0}'), 'somebody who does not exist'),
  (tests.items('[["Fish", 700, "Ana", "Eve"]]') || tests.owed('{"Ana": 1500, "Eve": 1500}'),
    'somebody from another group in an item')
) as bad (payload, what);

-- The sums.
select throws_ok(
  format('select tests.save(%L)', payload
    || case target when 'a new expense' then '{"id": "e0e00000-0000-4000-8000-000000000009"}' else '{}' end::jsonb),
  'PT422', 'sums_do_not_match', format('refused in %s: %s', target, what)
)
from (values
  (tests.paid('{"Ana": 2999}'), 'one cent too little paid'),
  (tests.paid('{"Ana": 3000, "Ben": 1}'), 'one cent too much paid'),
  (tests.owed('{"Ana": 1500, "Ben": 1499}'), 'one cent that nobody owes'),
  (tests.owed('{"Ana": 1500, "Ben": 1501}'), 'one cent too much owed'),
  ('{"total_minor": 3001}', 'another total')
) as bad (payload, what)
cross join unnest(array['a new expense', 'a change']) as target;

-- The first reason in the list of the contract is the answer.
select throws_ok(
  format('select tests.save(%L)', payload), state, key, format('%s before %s', key, what)
)
from (values
  ('{"rev": 1, "currency": "USD"}'::jsonb, 'PT422', 'invalid_payload', 'the currency'),
  ('{"currency": "USD"}' || tests.paid('{"Eve": 1}'), 'PT409', 'currency_mismatch', 'an unknown member'),
  (tests.paid('{"Eve": 1}'), 'PT404', 'member_not_found', 'the sums')
) as several (payload, state, key, what);
select tests.forbid_writes(false);
select is(tests.group_rev(), 11::bigint, 'nothing of all this changed the number of the group');
select is(tests.parts(), 'Ana 3000 | Ana 1500, Ben 1500', 'or the dinner');

-- A change. -------------------------------------------------------------------------------------------

reset role;
update public.expenses set created_at = now() - interval '1 day', updated_at = now() - interval '1 day'
where id = :'dinner';
select tests.login(:'ben');
select is(
  tests.save(tests.items('[["Fish", 700, "Ana", "Tom"], ["Water", 300, "Tom"]]')
    || tests.paid('{"Tom": 500, "Ben": 500}') || tests.owed('{"Tom": 700, "Ana": 300}')
    || '{"description": "Late dinner", "total_minor": 1000, "expense_date": "2026-12-21"}'),
  '{"status": "ok", "rev": 12}', 'any member can change everything'
);
select is(
  tests.expense() || jsonb_build_object('parts', tests.parts()),
  '{"description": "Late dinner", "total_minor": 1000, "currency": "EUR", "split_method": "itemized",
    "expense_date": "2026-12-21", "deleted_at": null, "rev": 12,
    "parts": "Ben 500, Tom 500 | Ana 300, Tom 700 | Fish 700 Ana Tom, Water 300 Tom"}',
  'the parts are replaced as a whole'
);
select results_eq(
  format('select created_by, updated_by, created_at, updated_at from public.expenses where id = %L', :'dinner'),
  format($$ values (%L::uuid, %L::uuid, now() - interval '1 day', now()) $$, :'ana', :'ben'),
  'Ana stays the one who added it, Ben is the one who changed it'
);

-- A missing key means unchanged.
select is(tests.change('{"description": "Dinner"}') ->> 'status', 'ok', 'only the description');
select is(
  tests.expense() || jsonb_build_object('parts', tests.parts()),
  '{"description": "Dinner", "total_minor": 1000, "currency": "EUR", "split_method": "itemized",
    "expense_date": "2026-12-21", "deleted_at": null, "rev": 13,
    "parts": "Ben 500, Tom 500 | Ana 300, Tom 700 | Fish 700 Ana Tom, Water 300 Tom"}',
  'everything else stays'
);
select is(tests.change('{}'), '{"status": "ok", "rev": 14}', 'nothing at all is a change too');
select throws_ok(
  $$ select tests.change('{"total_minor": 1001}') $$, 'PT422', 'sums_do_not_match',
  'the sums are checked with what is stored'
);
select throws_ok(
  $$ select tests.change('{"split_method": "shares"}') $$, 'PT422', 'invalid_payload', 'and so are the weights'
);
select throws_ok(
  $$ select tests.change('{"split_method": "exact", "items": [{"label": "Fish", "amount_minor": 1,
    "member_ids": ["d5089821-ec6e-5ec3-a97c-3512e2c1324b"]}]}') $$,
  'PT422', 'invalid_payload', 'items for another method are refused'
);
select tests.change('{"split_method": "exact", "deleted": false}');
select is(
  tests.parts(), 'Ben 500, Tom 500 | Ana 300, Tom 700', 'but the old ones go away with the old method'
);

-- 100 people and 100 items. -----------------------------------------------------------------------------

reset role;
insert into public.group_members (id, group_id, placeholder_name, rev)
select format('72000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid, :'trip', 'Person ' || n, 1
from generate_series(1, 101) as n;
select tests.login(:'ana');
select is(
  tests.write('save_expense', tests.crowd(100, 100, 100)) ->> 'status', 'ok',
  '100 payers, 100 people who take part and 100 items'
);
select throws_ok(
  format('select tests.write(%L, tests.crowd(%s))', 'save_expense', counts), 'PT422', 'invalid_payload',
  'refused: 101 ' || what
)
from (values ('101, 100, 100', 'payers'), ('100, 101, 100', 'people who take part'), ('100, 100, 101', 'items'))
  as crowds (counts, what);

-- A large expense counts as several writes of the day: one more for every 4,096 bytes. -------------------------

select tests.crowd(100, 100, 100) as crowd \gset
select is(tests.price(tests.payload('{}')), 1, 'a normal expense counts as one write');
select is(tests.price(:'crowd'), 11, 'one with 100 payers, 100 splits and 100 items counts as eleven');
select is(
  tests.price('{"id": "e0e00000-0000-4000-8000-000000000008", "description": "Party",
    "group_id": "60000000-0000-4000-8000-000000000003"}'),
  11, 'so does a small change of it, because all its parts are written again'
);
reset role;
update private.daily_writes set writes = 1990 where user_id = :'ana';
select tests.login(:'ana');
select tests.forbid_writes(true);
select throws_ok(
  format('select tests.write(%L, %L)', 'save_expense', :'crowd'), 'PT429', 'daily_limit',
  'refused when fewer than eleven are left'
);
select tests.forbid_writes(false);
select is(tests.writes_today(), 1990, 'a refused one counts for nothing');
select is(tests.price(tests.payload('{}')), 1, 'a normal expense still fits');
reset role;
update private.daily_writes set writes = 1989 where user_id = :'ana';
select tests.login(:'ana');
select is(tests.price(:'crowd'), 11, 'the last eleven of the day are enough');
select throws_ok(
  $$ select tests.save('{"total_minor": 1}') $$, 'PT429', 'daily_limit', 'then nothing is left'
);
reset role;
update private.daily_writes set writes = 1 where user_id = :'ana';
select tests.login(:'ana');
select is(
  tests.price('{"id": "e0e00000-0000-4000-8000-000000000008", "deleted": true,
    "group_id": "60000000-0000-4000-8000-000000000003"}'),
  1, 'deleting a large one is one write: its parts stay'
);
select is(
  tests.price(:'crowd'::jsonb || '{"id": "e0e00000-0000-4000-8000-000000000018", "deleted": true}'), 11,
  'but not when the server has never seen it: then all of it is stored'
);
select is(tests.price(:'crowd'), 1, 'saving what is deleted already is one write');

-- Deleting. -------------------------------------------------------------------------------------------

select tests.save() -> 'rev' as rev \gset
select tests.login(:'ben');
select is(
  tests.change('{"deleted": true, "description": "", "total_minor": 5, "whatever": 1}'),
  jsonb_build_object('status', 'ok', 'rev', :rev + 1), 'deleting: the other keys do not matter'
);
select is(
  tests.expense() - 'deleted_at' || jsonb_build_object('parts', tests.parts()),
  jsonb_build_object('description', 'Dinner', 'total_minor', 3000, 'currency', 'EUR', 'split_method', 'equal',
    'expense_date', '2026-12-20', 'rev', :rev + 1, 'parts', 'Ana 3000 | Ana 1500, Ben 1500'),
  'the content stays as it was, with a new number'
);
select results_eq(
  format('select created_by, updated_by, deleted_at from public.expenses where id = %L', :'dinner'),
  format('values (%L::uuid, %L::uuid, now())', :'ana', :'ben'), 'and with who deleted it and when'
);
select is(
  answer, jsonb_build_object('status', 'gone', 'rev', :rev + 1), what || ' a deleted expense: gone'
)
from (values
  (1, tests.save(), 'saving'), (2, tests.change('{"deleted": true}'), 'deleting'),
  (3, tests.save('{"total_minor": -1, "currency": "USD"}'), 'saving nonsense in')
) as answers (step, answer, what) order by step;
select is(tests.group_rev(), :rev + 1::bigint, 'and the number of the group stays');

-- Added and deleted offline: the deletion arrives first.
select is(
  tests.save('{"id": "e0e00000-0000-4000-8000-000000000006", "deleted": true, "currency": "USD"}'),
  jsonb_build_object('status', 'ok', 'rev', :rev + 2),
  'an expense that the server never saw can be deleted, also one in an old currency'
);
select ok(
  (select deleted_at = now() and currency = 'USD' and tests.parts(id) = 'Ana 3000 | Ana 1500, Ben 1500'
    from public.expenses where id = :'lunch'),
  'it leaves a complete row'
);
select is(
  tests.save('{"id": "e0e00000-0000-4000-8000-000000000006"}'),
  jsonb_build_object('status', 'gone', 'rev', :rev + 2), 'so the first save, which arrives later, gets gone'
);
select throws_ok(
  format('select tests.save(%L)', payload || '{"id": "e0e00000-0000-4000-8000-000000000009", "deleted": true}'),
  state, key, 'also in a new deleted expense: ' || key
)
from (values
  ('{"expense_date": "today"}'::jsonb, 'PT422', 'invalid_payload'),
  (tests.paid('{"Eve": 3000}'), 'PT404', 'member_not_found'),
  (tests.paid('{"Ana": 1}'), 'PT422', 'sums_do_not_match')
) as bad (payload, state, key);

-- Whose expense it is. ----------------------------------------------------------------------------------

select tests.login(:'ana');
select tests.save('{"id": "e0e00000-0000-4000-8000-000000000007", "description": "Museum"}');
select tests.login(:'cleo');
select tests.refused('not_a_member', 'a stranger');
select throws_ok(
  $$ select tests.save('{"group_id": "62000000-0000-4000-8000-000000000000"}') $$, 'PT403', 'not_a_member',
  'a group that does not exist gives the same answer'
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
  $$ select tests.write('save_expense', '{}') $$, '42501', 'permission denied for schema api',
  'somebody who is not signed in cannot save an expense'
);

-- The server can make an expense with an id that is not random. Everybody can change and delete it like any other,
-- but no app can add one.
reset role;
insert into public.expenses (id, group_id, description, total_minor, currency, split_method, expense_date,
  created_by, updated_by, rev)
values ('11cd1c44-6d0c-5c5a-a5c0-0a3a7a5b0a11', :'trip', 'Rent', 3000, 'EUR', 'equal', '2026-12-01', :'ana', :'ana',
  private.next_rev(:'trip'));
insert into public.expense_payers values ('11cd1c44-6d0c-5c5a-a5c0-0a3a7a5b0a11', :'trip', tests.person('Ana'), 3000);
insert into public.expense_splits values ('11cd1c44-6d0c-5c5a-a5c0-0a3a7a5b0a11', :'trip', tests.person('Ben'), 3000);
create function tests.change_rent(p jsonb) returns jsonb language sql
as $$
  select tests.write('save_expense', '{"id": "11cd1c44-6d0c-5c5a-a5c0-0a3a7a5b0a11",
    "group_id": "60000000-0000-4000-8000-000000000003"}' || p)
$$;
grant execute on function tests.change_rent(jsonb) to authenticated;
select tests.login(:'ben');
select is(
  tests.change_rent('{"description": "Rent and power", "total_minor": 4000}' || tests.paid('{"Ana": 4000}')
    || tests.owed('{"Ana": 2000, "Ben": 2000}')) ->> 'status',
  'ok', 'an expense that the server made can be changed'
);
select is(
  tests.parts('11cd1c44-6d0c-5c5a-a5c0-0a3a7a5b0a11'), 'Ana 4000 | Ana 2000, Ben 2000', 'also its amounts'
);
select is(tests.change_rent('{"deleted": true}') ->> 'status', 'ok', 'and deleted');
select is(tests.change_rent('{"description": "Rent"}') ->> 'status', 'gone', 'and then it stays deleted');
select throws_ok(
  format('select tests.save(%L)', jsonb_build_object('id', id)), 'PT422', 'invalid_payload',
  'but an app cannot add one with an id of ' || what
)
from (values
  ('11cd1c44-6d0c-5c5a-a5c0-0a3a7a5b0a12', 'version 5'),
  ('019b4d8e-7e1b-7000-8000-000000000000', 'version 7')
) as ids (id, what);

-- Ana is in both groups. An expense never moves from one to the other.
select tests.login(:'ana');
select throws_ok(
  $$ select tests.save('{"id": "e0e00000-0000-4000-8000-000000000007",
    "group_id": "61000000-0000-4000-8000-000000000000"}') $$,
  'PT422', 'invalid_payload', 'the id of an expense in another group is refused, before the wrong currency'
);
select throws_ok(
  $$ select tests.save('{"id": "e0e00000-0000-4000-8000-000000000007", "deleted": true,
    "group_id": "61000000-0000-4000-8000-000000000000"}') $$,
  'PT422', 'invalid_payload', 'also for deleting'
);
select is(tests.expense('e0e00000-0000-4000-8000-000000000007') ->> 'description', 'Museum', 'nothing changed');

-- Somebody who left. --------------------------------------------------------------------------------------

-- Tom paid the taxi and takes part in the lunch. Then he leaves.
select tests.write('save_expense', tests.payload(change || jsonb_build_object('id', id)))
from (values
  ('e2000000-0000-4000-8000-000000000001', '{"description": "Taxi"}' || tests.paid('{"Tom": 1000, "Ana": 2000}')),
  ('e2000000-0000-4000-8000-000000000002', '{"split_method": "shares"}'
    || tests.owed('{"Ana": [1000, 1], "Tom": [2000, 2]}')),
  ('e2000000-0000-4000-8000-000000000003', tests.items('[["Fish", 700, "Tom"], ["Water", 300, "Ben", "Tom"]]')
    || tests.owed('{"Ben": 1000, "Tom": 2000}'))
) as expenses (id, change);
reset role;
update public.group_members set deleted_at = now() where id = :'tom';
select tests.login(:'ben');
select is(
  tests.with_tom(number, change) ->> 'status', 'ok', 'an expense with somebody who left: ' || what
)
from (values
  (1, '{"description": "Taxi to the airport", "expense_date": "2026-12-19"}'::jsonb,
    'the text and the day can change'),
  (1, tests.payload(jsonb_build_object('payers',
    (tests.paid('{"Tom": 1000}') -> 'payers') || (tests.paid('{"Ana": 2000}') -> 'payers'))),
    'the same payers, first Tom'),
  (1, tests.payload(jsonb_build_object('payers',
    (tests.paid('{"Ana": 2000}') -> 'payers') || (tests.paid('{"Tom": 1000}') -> 'payers'))),
    'the same payers, first Ana'),
  (3, tests.payload(tests.items('[[" Fish ", 700, "Tom"], ["Water", 300, "Tom", "Ben"]]')
    || tests.owed('{"Tom": 2000, "Ben": 1000}')), 'the same items again')
) as good (number, change, what);
select tests.forbid_writes(true);
select throws_ok(
  format('select tests.with_tom(%s, %L)', number, change), 'PT409', 'member_left',
  'refused with somebody who left: ' || what
)
from (values
  (1, '{"total_minor": 3001}' || tests.paid('{"Tom": 1000, "Ana": 2001}') || tests.owed('{"Ana": 1500, "Ben": 1501}'),
    'another total'),
  (1, '{"split_method": "exact"}', 'another method'),
  (1, tests.paid('{"Tom": 999, "Ana": 2001}'), 'other payers'),
  (1, tests.paid('{"Ana": 3000}'), 'an expense without him'),
  (1, tests.owed('{"Ana": 1000, "Ben": 2000}'), 'other splits, although his balance stays'),
  (2, tests.owed('{"Ana": [1000, 2], "Tom": [2000, 4]}'), 'other weights with the same amounts'),
  (3, tests.items('[["Fish", 701, "Tom"], ["Water", 300, "Ben", "Tom"]]'), 'another price of an item'),
  (3, tests.items('[["Meat", 700, "Tom"], ["Water", 300, "Ben", "Tom"]]'), 'another item'),
  (3, tests.items('[["Water", 300, "Ben", "Tom"], ["Fish", 700, "Tom"]]'), 'another order of the items'),
  (3, tests.items('[["Fish", 700, "Tom", "Ben"], ["Water", 300, "Ben", "Tom"]]'), 'other people of an item'),
  (1, '{"deleted": true}', 'deleting'),
  (2, '{"deleted": true}', 'deleting an expense that he did not pay'),
  (4, tests.payload(tests.owed('{"Ana": 1500, "Tom": 1500}')), 'a new expense'),
  (4, tests.payload(tests.paid('{"Ana": 3000, "Tom": 0}')), 'a new expense, also when he paid nothing'),
  (2, '{"total_minor": 1}', 'wrong sums: he comes first')
) as bad (number, change, what);
select throws_ok(
  format('select tests.save(%L)',
    '{"id": "e0e00000-0000-4000-8000-000000000007"}' || tests.owed('{"Ana": 1500, "Tom": 1500}')),
  'PT409', 'member_left', 'he cannot be put into an expense that he was not in'
);
select tests.forbid_writes(false);
select is(
  tests.with_tom(4, tests.payload(tests.owed('{"Ana": 1500, "Tom": 1500}') || '{"deleted": true}')) ->> 'status',
  'ok', 'a new expense that is deleted already changes nothing for him'
);
reset role;
update public.group_members set deleted_at = null where id = :'tom';
select tests.login(:'ben');
select is(
  tests.with_tom(1, tests.paid('{"Ana": 3000}')) ->> 'status', 'ok', 'after he was added again, everything can change'
);
select is(tests.with_tom(2, '{"deleted": true}') ->> 'status', 'ok', 'and be deleted');

-- Repeated, late and crossed requests. ----------------------------------------------------------------------

\set museum '{"id": "e0e00000-0000-4000-8000-000000000007", "group_id": "60000000-0000-4000-8000-000000000003"}'
select tests.write('save_expense', :'museum'::jsonb || '{"description": "First"}',
  p_op => '0b000000-0000-4000-8000-000000000001', p_seq => 1000) as answer \gset
select is(
  tests.write('save_expense', :'museum'::jsonb || '{"description": "Second"}',
    p_op => '0b000000-0000-4000-8000-000000000001', p_seq => 1001),
  :'answer'::jsonb, 'a repeated request gets the first answer'
);
select tests.login(:'ana');
select tests.write('save_expense', :'museum'::jsonb || '{"description": "Ana"}',
  p_device => 'de000000-0000-4000-8000-000000000011', p_seq => 1) -> 'rev' as rev \gset
select tests.login(:'ben');
select is(
  tests.write('save_expense', :'museum'::jsonb || '{"description": "First"}',
    p_op => '0b000000-0000-4000-8000-000000000001', p_seq => 1000),
  :'answer'::jsonb, 'also when somebody else changed the expense in between'
);
select is(
  tests.expense('e0e00000-0000-4000-8000-000000000007') ->> 'description', 'Ana',
  'whose change stays: the last one to arrive wins'
);
select is(
  tests.write('save_expense', :'museum'::jsonb || '{"description": "Late"}', p_seq => 999),
  jsonb_build_object('status', 'stale', 'rev', :rev), 'a late request gets the number the expense has now'
);
select is(
  tests.write('save_expense', :'museum'::jsonb || '{"deleted": true}', p_seq => 999),
  jsonb_build_object('status', 'stale', 'rev', :rev), 'also when it wants to delete'
);
select is(tests.group_rev(), :rev::bigint, 'none of them changed the number of the group');
select throws_ok(
  $$ select tests.write('save_expense', '{"id": "e0e00000-0000-4000-8000-000000000007",
    "group_id": "60000000-0000-4000-8000-000000000003", "total_minor": 1}',
    p_op => '0b000000-0000-4000-8000-000000000002', p_seq => 5000) $$,
  'PT422', 'sums_do_not_match', 'a refused request'
);
select is(
  tests.write('save_expense', :'museum'::jsonb, p_op => '0b000000-0000-4000-8000-000000000002', p_seq => 1003),
  jsonb_build_object('status', 'ok', 'rev', :rev + 1), 'leaves neither its id nor its number behind'
);
-- After 90 days nobody remembers the request.
reset role;
truncate private.client_ops, private.device_counters;
select tests.login(:'ben');
select is(
  tests.write('save_expense', :'museum'::jsonb || '{"description": "First"}',
    p_op => '0b000000-0000-4000-8000-000000000001', p_seq => 1000),
  jsonb_build_object('status', 'ok', 'rev', :rev + 2), 'after 90 days, a repeated request is a new change'
);

-- The sums and the foreign keys, for every later function that writes expenses. ---------------------------

select lives_ok('set constraints all immediate', 'everything that was saved adds up at the end of the transaction');
reset role;
select throws_ok(statement, state, null, 'refused: ' || what)
from (values
  ($$ update public.expenses set total_minor = 3001 where id = 'e0e00000-0000-4000-8000-000000000007' $$,
    '23514', 'another total alone'),
  ($$ update public.expense_payers set paid_minor = 2999
      where expense_id = 'e0e00000-0000-4000-8000-000000000007' $$, '23514', 'another amount paid'),
  ($$ update public.expense_splits set owed_minor = owed_minor + 1
      where expense_id = 'e0e00000-0000-4000-8000-000000000007' $$, '23514', 'other splits'),
  ($$ delete from public.expense_payers where expense_id = 'e0e00000-0000-4000-8000-000000000007' $$,
    '23514', 'an expense without a payer'),
  ($$ delete from public.expense_splits where expense_id = 'e0e00000-0000-4000-8000-000000000007'
      and member_id = '3cd922ad-efeb-5cb7-ab1e-266b5834763a' $$, '23514', 'one split less'),
  ($$ insert into public.expense_payers
      values ('e0e00000-0000-4000-8000-000000000007', '60000000-0000-4000-8000-000000000003',
        '70000000-0000-4000-8000-000000000001', 1) $$, '23514', 'one payer more'),
  ($$ insert into public.expenses (id, group_id, description, total_minor, currency, split_method, expense_date,
        created_by, updated_by, rev)
      select gen_random_uuid(), group_id, 'x', 1, 'EUR', 'equal', '2026-12-20', created_by, created_by, 1
      from public.expenses limit 1 $$, '23514', 'an expense without parts'),
  ($$ insert into public.expense_payers
      values ('e0e00000-0000-4000-8000-000000000007', '60000000-0000-4000-8000-000000000003',
        '70000000-0000-4000-8000-000000000003', 0) $$, '23503', 'a payer from another group'),
  ($$ insert into public.expense_payers
      values ('e0e00000-0000-4000-8000-000000000007', '61000000-0000-4000-8000-000000000000',
        '70000000-0000-4000-8000-000000000003', 0) $$, '23503', 'a payer who says that the group is another one')
) as bad (statement, state, what);

-- At the end of the transaction the role is that of the app. Cleo cannot see the expense, the check can.
set constraints all deferred;
update public.expenses set total_minor = 3001 where id = 'e0e00000-0000-4000-8000-000000000007';
select tests.login(:'cleo');
select throws_ok(
  'set constraints all immediate', '23514', null, 'the check sees rows that the policies hide'
);
reset role;
update public.expenses set total_minor = 3000 where id = 'e0e00000-0000-4000-8000-000000000007';
select lives_ok('set constraints all immediate', 'only the end of the transaction counts');

select * from finish();
rollback;
