-- The worked example of docs/SYNC_CONTRACT.md (section 8) word for word, the pages of sync_group, and who can see
-- expenses and payments.
begin;
\ir support/helpers.psql
select plan(67);

select tests.create_user('ana@example.com', 'Ana Silva', 'a11a0000-0000-4000-8000-000000000001') as ana \gset
select tests.create_user('ben@example.com', 'Ben Roth', 'b0b00000-0000-4000-8000-000000000002') as ben \gset
select tests.create_user('cleo@example.com', 'Cleo Marin') as cleo \gset
\set trip 60000000-0000-4000-8000-000000000003
\set dinner e0e00000-0000-4000-8000-000000000004

-- The nets of the trip as "name net, name net".
create function tests.nets() returns text language sql security definer
as $$
  select string_agg(format('%s %s', coalesce(p.display_name, m.placeholder_name), n.net_minor), ', '
    order by coalesce(p.display_name, m.placeholder_name))
  from private.group_nets('60000000-0000-4000-8000-000000000003') n
  join public.group_members m on m.id = n.member_id
  left join public.profiles p on p.id = m.user_id
$$;
-- A page of the trip: the numbers of its expenses, of its payments, next_after and has_more.
create function tests.page(p_after bigint, p_limit int) returns text language sql
as $$
  select format('%s | %s | %s %s',
    (select string_agg(e ->> 'rev', ' ') from jsonb_array_elements(answer -> 'expenses') as e),
    (select string_agg(s ->> 'rev', ' ') from jsonb_array_elements(answer -> 'settlements') as s),
    answer -> 'next_after', answer -> 'has_more')
  from api.sync_group('60000000-0000-4000-8000-000000000003', p_after, p_limit) as answer
$$;
-- The tables with expenses and payments in which this user can read something. Empty for somebody who sees nothing.
create function tests.visible() returns text language sql
as $$
  select concat_ws(', ',
    (select 'expenses' from public.expenses limit 1),
    (select 'payers' from public.expense_payers limit 1),
    (select 'splits' from public.expense_splits limit 1),
    (select 'items' from public.expense_items limit 1),
    (select 'item_members' from public.expense_item_members limit 1),
    (select 'settlements' from public.settlements limit 1),
    (select 'sync_group' where api.sync_group('60000000-0000-4000-8000-000000000003') is not null)
  )
$$;
grant execute on function tests.nets(), tests.page(bigint, int), tests.visible() to authenticated;

-- The worked example. ---------------------------------------------------------------------------------

select tests.login(:'ana');
select is(
  api.save_group('0b000000-0000-4000-8000-000000000011', 'de000000-0000-4000-8000-000000000010', 1, '{
    "id": "60000000-0000-4000-8000-000000000003",
    "name": "Lisbon Trip",
    "type": "trip",
    "default_currency": "EUR",
    "simplify_debts": false
  }'),
  '{"status": "ok", "rev": 1}', '1. Ana creates the group'
);
reset role;
select tests.add_member(:'trip', :'ben'); -- 2.
select tests.login(:'ana');
select is(
  tests.write('save_expense', '{
    "id": "e0e00000-0000-4000-8000-000000000004",
    "group_id": "60000000-0000-4000-8000-000000000003",
    "description": "Dinner",
    "total_minor": 3000,
    "currency": "EUR",
    "split_method": "equal",
    "expense_date": "2026-12-20",
    "payers": [{"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "paid_minor": 3000}],
    "splits": [
      {"member_id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a", "owed_minor": 1500, "weight": null},
      {"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "owed_minor": 1500, "weight": null}
    ],
    "items": []
  }'),
  '{"status": "ok", "rev": 3}', '3. Ana paid 30.00 for both'
);
select is(tests.nets(), 'Ana Silva 1500, Ben Roth -1500', 'Ben owes Ana 15.00');
select tests.login(:'ben');
select is(
  tests.write('add_settlement', '{
    "id": "d0000000-0000-4000-8000-000000000005",
    "group_id": "60000000-0000-4000-8000-000000000003",
    "from_member": "3cd922ad-efeb-5cb7-ab1e-266b5834763a",
    "to_member": "d5089821-ec6e-5ec3-a97c-3512e2c1324b",
    "amount_minor": 1500,
    "currency": "EUR",
    "method": "cash",
    "note": "Dinner",
    "settled_on": "2026-12-21"
  }'),
  '{"status": "ok", "rev": 4}', '4. Ben pays 15.00 back'
);
select is(tests.nets(), 'Ana Silva 0, Ben Roth 0', 'both are even');
select '{
  "id": "37f2cb5f-92f0-5fb3-a426-87cee448f39f",
  "group_id": "60000000-0000-4000-8000-000000000003",
  "reverses_id": "d0000000-0000-4000-8000-000000000005"
}' as undo \gset
select tests.login(:'ana');
select is(tests.write('add_settlement', :'undo'), '{"status": "ok", "rev": 5}', '5. Ana undoes it');
select is(tests.nets(), 'Ana Silva 1500, Ben Roth -1500', 'Ben owes Ana 15.00 again');
select tests.login(:'ben');
select is(
  tests.write('add_settlement', :'undo'), '{"status": "ok", "rev": 5}',
  'if Ben undoes it too, he gets the same answer'
);

-- The times of a test are all the same. So they are checked against that moment and then taken out.
reset role;
create function tests.without_times(p jsonb) returns jsonb language sql
as $$
  select case jsonb_typeof(p)
    when 'object' then (
      select jsonb_object_agg(key, tests.without_times(value)) from jsonb_each(p)
      where not (key in ('created_at', 'updated_at') and (value #>> '{}')::timestamptz = now())
    )
    when 'array' then (
      select coalesce(jsonb_agg(tests.without_times(value) order by n), '[]')
      from jsonb_array_elements(p) with ordinality as list (value, n)
    )
    else p
  end
$$;
grant execute on function tests.without_times(jsonb) to authenticated;
select tests.login(:'ben');
select is(
  tests.without_times(api.sync_group(:'trip', 0)),
  '{
    "group": {
      "id": "60000000-0000-4000-8000-000000000003",
      "name": "Lisbon Trip",
      "type": "trip",
      "default_currency": "EUR",
      "simplify_debts": false,
      "created_by": "a11a0000-0000-4000-8000-000000000001",
      "rev": 5
    },
    "members": [
      {
        "id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a",
        "user_id": "b0b00000-0000-4000-8000-000000000002",
        "name": "Ben Roth",
        "avatar_path": null,
        "role": "member",
        "rev": 2,
        "deleted_at": null
      },
      {
        "id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b",
        "user_id": "a11a0000-0000-4000-8000-000000000001",
        "name": "Ana Silva",
        "avatar_path": null,
        "role": "owner",
        "rev": 1,
        "deleted_at": null
      }
    ],
    "expenses": [
      {
        "id": "e0e00000-0000-4000-8000-000000000004",
        "description": "Dinner",
        "total_minor": 3000,
        "currency": "EUR",
        "split_method": "equal",
        "expense_date": "2026-12-20",
        "created_by": "a11a0000-0000-4000-8000-000000000001",
        "updated_by": "a11a0000-0000-4000-8000-000000000001",
        "deleted_at": null,
        "rev": 3,
        "payers": [{"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "paid_minor": 3000}],
        "splits": [
          {"member_id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a", "owed_minor": 1500, "weight": null},
          {"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "owed_minor": 1500, "weight": null}
        ],
        "items": []
      }
    ],
    "settlements": [
      {
        "id": "d0000000-0000-4000-8000-000000000005",
        "from_member": "3cd922ad-efeb-5cb7-ab1e-266b5834763a",
        "to_member": "d5089821-ec6e-5ec3-a97c-3512e2c1324b",
        "amount_minor": 1500,
        "currency": "EUR",
        "method": "cash",
        "note": "Dinner",
        "settled_on": "2026-12-21",
        "reverses_id": null,
        "created_by": "b0b00000-0000-4000-8000-000000000002",
        "rev": 4
      },
      {
        "id": "37f2cb5f-92f0-5fb3-a426-87cee448f39f",
        "from_member": "d5089821-ec6e-5ec3-a97c-3512e2c1324b",
        "to_member": "3cd922ad-efeb-5cb7-ab1e-266b5834763a",
        "amount_minor": 1500,
        "currency": "EUR",
        "method": "cash",
        "note": null,
        "settled_on": "2026-12-21",
        "reverses_id": "d0000000-0000-4000-8000-000000000005",
        "created_by": "a11a0000-0000-4000-8000-000000000001",
        "rev": 5
      }
    ],
    "next_after": 5,
    "has_more": false
  }',
  '6. Ben loads the group on a new phone'
);
select is(tests.page(0, 2), '3 | 4 | 4 true', 'with a limit of 2 the first page holds the expense and the payment');
select lives_ok('set constraints all immediate', 'the check at the end of the transaction agrees');
set constraints all deferred;

-- The expense with items that the next checks need, as number 6.
select is(
  tests.write('save_expense', '{
    "id": "e0e00000-0000-4000-8000-000000000006",
    "group_id": "60000000-0000-4000-8000-000000000003",
    "description": "Lunch",
    "total_minor": 1000,
    "currency": "EUR",
    "split_method": "itemized",
    "expense_date": "2026-12-22",
    "payers": [{"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "paid_minor": 600},
      {"member_id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a", "paid_minor": 400}],
    "splits": [{"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "owed_minor": 850, "weight": null},
      {"member_id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a", "owed_minor": 150, "weight": null}],
    "items": [
      {"label": "Water", "amount_minor": 300,
        "member_ids": ["d5089821-ec6e-5ec3-a97c-3512e2c1324b", "3cd922ad-efeb-5cb7-ab1e-266b5834763a"]},
      {"label": "Fish", "amount_minor": 700, "member_ids": ["d5089821-ec6e-5ec3-a97c-3512e2c1324b"]}
    ]
  }'),
  '{"status": "ok", "rev": 6}', 'an expense with items'
);
select is(
  (select jsonb_build_object('payers', e -> 'payers', 'splits', e -> 'splits', 'items', e -> 'items')
    from jsonb_array_elements(api.sync_group(:'trip', 5) -> 'expenses') as e),
  '{
    "payers": [{"member_id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a", "paid_minor": 400},
      {"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "paid_minor": 600}],
    "splits": [{"member_id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a", "owed_minor": 150, "weight": null},
      {"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "owed_minor": 850, "weight": null}],
    "items": [
      {"position": 1, "label": "Water", "amount_minor": 300,
        "member_ids": ["3cd922ad-efeb-5cb7-ab1e-266b5834763a", "d5089821-ec6e-5ec3-a97c-3512e2c1324b"]},
      {"position": 2, "label": "Fish", "amount_minor": 700, "member_ids": ["d5089821-ec6e-5ec3-a97c-3512e2c1324b"]}
    ]
  }',
  'people come sorted by id, items in their order'
);

-- Pages. ----------------------------------------------------------------------------------------------

select is(tests.page(p_after, p_limit), page, format('after %s, limit %s', p_after, p_limit))
from (values
  (0, 100, '3 6 | 4 5 | 6 false'),
  (null, null, '3 6 | 4 5 | 6 false'),
  (-5, 100, '3 6 | 4 5 | 6 false'),
  (0, 4, '3 6 | 4 5 | 6 false'),
  (0, 1, '3 |  | 3 true'),
  (0, 0, '3 |  | 3 true'),
  (0, -1, '3 |  | 3 true'),
  (3, 1, ' | 4 | 4 true'),
  (4, 1, ' | 5 | 5 true'),
  (4, 2, '6 | 5 | 6 false'),
  (5, 1, '6 |  | 6 false'),
  (6, 100, ' |  | 6 false'),
  (100, 100, ' |  | 6 false')
) as pages (p_after, p_limit, page);
select is(
  jsonb_array_length(api.sync_group(:'trip', 5, 1) -> 'members'), 2, 'every page has all members'
);
select tests.write('save_group', '{"id": "60000000-0000-4000-8000-000000000003", "name": "Lisbon"}');
select is(tests.page(6, 100), ' |  | 7 false', 'a change of the group alone: the next number is that of the group');

-- No function gives one number to two rows, but a page has to be right even then.
reset role;
insert into public.settlements (id, group_id, from_member, to_member, amount_minor, currency, method, settled_on,
  created_by, rev)
select gen_random_uuid(), group_id, from_member, to_member, 1, currency, method, settled_on, created_by, 6
from public.settlements, generate_series(1, 2) where rev = 4;
select tests.login(:'ben');
select is(tests.page(4, 2), '6 | 5 6 6 | 7 false', 'a page never ends in the middle of a number');
select is(tests.page(3, 1), ' | 4 | 4 true', 'and never leaves one out');

-- 150 more payments. Nobody can ask for more than 100 rows at once, because the whole answer is made in memory.
reset role;
insert into public.settlements (id, group_id, from_member, to_member, amount_minor, currency, method, settled_on,
  created_by, rev)
select gen_random_uuid(), group_id, from_member, to_member, 1, currency, method, settled_on, created_by, 7 + n
from public.settlements, generate_series(1, 150) as n where rev = 4;
update public.groups set rev = 157 where id = :'trip';
select tests.login(:'ben');
select results_eq(
  format('select jsonb_array_length(a -> ''settlements''), a -> ''next_after''
    from api.sync_group(%L, 7, %s) as a', :'trip', p_limit),
  format('values (%s, %L::jsonb)', rows, 7 + rows), format('a limit of %s gives %s rows', p_limit, rows)
)
from (values ('100', 100), ('101', 100), ('2147483647', 100), ('null', 100)) as limits (p_limit, rows);

-- Everything exactly once, in pages of 7.
create temp table pulled (rev bigint, kind text);
do $$
declare
  v_after bigint := 0;
  v_page jsonb;
begin
  loop
    v_page := api.sync_group('60000000-0000-4000-8000-000000000003', v_after, 7);
    insert into pulled
    select (e ->> 'rev')::bigint, 'expense' from jsonb_array_elements(v_page -> 'expenses') as e
    union all
    select (s ->> 'rev')::bigint, 'payment' from jsonb_array_elements(v_page -> 'settlements') as s;
    v_after := (v_page ->> 'next_after')::bigint;
    exit when not (v_page ->> 'has_more')::boolean;
  end loop;
end
$$;
select bag_eq(
  'select * from pulled',
  $$ select rev, 'expense' from public.expenses union all select rev, 'payment' from public.settlements $$,
  'all pages together hold every row once'
);

-- Everybody else sees nothing. --------------------------------------------------------------------------

\set all 'expenses, payers, splits, items, item_members, settlements, sync_group'
select is(tests.visible(), :'all', 'a member sees expenses and payments');
select tests.login(:'cleo');
select is(tests.visible(), '', 'a stranger sees nothing');
select tests.write('save_group', '{"id": "61000000-0000-4000-8000-000000000000", "name": "Home", "type": "home",
  "default_currency": "EUR"}');
select is(tests.visible(), '', 'also not as a member of another group');

reset role;
update public.group_members set deleted_at = now(), left_name = 'Ben Roth' where user_id = :'ben';
select tests.login(:'ben');
select is(tests.visible(), '', 'somebody who left sees nothing');
reset role;
update public.group_members set deleted_at = null, left_name = null where user_id = :'ben';

update public.profiles set status = 'disabled' where id = :'ben';
select tests.login(:'ben');
select is(tests.visible(), '', 'a disabled account sees nothing');
reset role;
update public.profiles set status = 'active' where id = :'ben';

update public.groups set deleted_at = now() where id = :'trip';
select tests.login(:'ana');
select is(tests.visible(), '', 'nobody sees a deleted group');
reset role;
update public.groups set deleted_at = null where id = :'trip';

select tests.login_anon();
select throws_ok(
  'select from public.' || name, '42501', 'permission denied for table ' || name, 'not signed in: ' || name
)
from unnest(array['expenses', 'expense_payers', 'expense_splits', 'expense_items', 'expense_item_members',
  'settlements']) as name;

-- Nobody writes directly, not even the owner. -------------------------------------------------------------

select tests.login(:'ana');
select throws_ok(
  format(statement, name), '42501', 'permission denied for table ' || name, format('refused: ' || statement, name)
)
from unnest(array['expenses', 'expense_payers', 'expense_splits', 'expense_items', 'expense_item_members',
  'settlements']) as name
cross join (values
  ('insert into public.%I select'), ('update public.%I set group_id = null'), ('delete from public.%I')
) as statements (statement);
select throws_ok(
  'select private.' || step, '42501', null, 'cannot be called alone: ' || step
)
from unnest(array['group_nets(gen_random_uuid())', 'expense_content(gen_random_uuid())']) as step;

select * from finish();
rollback;
