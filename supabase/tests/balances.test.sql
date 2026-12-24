-- private.group_nets: net = paid - owed + payments made - payments received. The numbers are those of
-- docs/MONEY_LOGIC.md and of docs/DESIGN.md, section 8. The tests of expense_core use the same ones.
begin;
\ir support/helpers.psql
select plan(17);

select tests.create_user('ansh@example.com', 'Ansh') as ansh \gset

-- A member without an account, with a short number in place of the id. Their group is the first digit.
create function tests.id(p_number int) returns uuid language sql
as $$ select format('70000000-0000-4000-8000-%s', lpad(p_number::text, 12, '0'))::uuid $$;
create function tests.group_id(p_number int) returns uuid language sql
as $$ select format('60000000-0000-4000-8000-%s', lpad(p_number::text, 12, '0'))::uuid $$;
create function tests.new_group(p_number int, p_name text, p_people text[]) returns void language sql
as $$
  select tests.write('save_group', jsonb_build_object('id', tests.group_id(p_number), 'name', p_name,
    'type', 'other', 'default_currency', 'EUR'));
  select tests.write('save_group_member', jsonb_build_object('group_id', tests.group_id(p_number),
    'id', tests.id(p_number * 10 + n::int), 'placeholder_name', name))
  from unnest(p_people) with ordinality as people (name, n);
$$;
create function tests.member(p_group int, p_name text) returns uuid language sql security definer
as $$
  select m.id from public.group_members m left join public.profiles p on p.id = m.user_id
  where m.group_id = tests.group_id(p_group) and coalesce(p.display_name, m.placeholder_name) = p_name
$$;
-- An expense that one person paid. p_owed: {"name": amount}. Returns its id.
create function tests.expense(p_group int, p_total bigint, p_payer text, p_owed jsonb) returns uuid
language plpgsql
as $$
declare
  v_id uuid := gen_random_uuid();
begin
  perform tests.write('save_expense', jsonb_build_object('id', v_id, 'group_id', tests.group_id(p_group),
    'description', 'x', 'total_minor', p_total, 'currency', 'EUR', 'split_method', 'exact',
    'expense_date', '2026-12-20',
    'payers', jsonb_build_array(jsonb_build_object('member_id', tests.member(p_group, p_payer),
      'paid_minor', p_total)),
    'splits', (select jsonb_agg(jsonb_build_object('member_id', tests.member(p_group, key), 'owed_minor', value,
      'weight', null)) from jsonb_each(p_owed))));
  return v_id;
end
$$;
create function tests.pay(p_group int, p_from text, p_to text, p_amount bigint) returns uuid
language plpgsql
as $$
declare
  v_id uuid := gen_random_uuid();
begin
  perform tests.write('add_settlement', jsonb_build_object('id', v_id, 'group_id', tests.group_id(p_group),
    'from_member', tests.member(p_group, p_from), 'to_member', tests.member(p_group, p_to),
    'amount_minor', p_amount, 'currency', 'EUR', 'method', 'cash', 'settled_on', '2026-12-21'));
  return v_id;
end
$$;
create function tests.nets(p_group int) returns table (name text, net numeric)
language sql security definer
as $$
  select coalesce(p.display_name, m.placeholder_name), n.net_minor
  from private.group_nets(tests.group_id(p_group)) n
  join public.group_members m on m.id = n.member_id
  left join public.profiles p on p.id = m.user_id
$$;
grant execute on all functions in schema tests to authenticated;

select tests.login(:'ansh');

-- docs/MONEY_LOGIC.md: "B owes A 50 and pays 50. Both nets are 0 afterwards." -------------------------------

select tests.new_group(1, 'Example', '{A, B, C}');
select set_eq(
  'select * from tests.nets(1)', $$ values ('Ansh', 0::numeric), ('A', 0), ('B', 0), ('C', 0) $$,
  'without expenses everybody is at 0'
);
select tests.expense(1, 50, 'A', '{"B": 50}') as taxi \gset
select set_eq(
  'select * from tests.nets(1)', $$ values ('Ansh', 0::numeric), ('A', 50), ('B', -50), ('C', 0) $$, 'B owes A 50'
);
select tests.pay(1, 'B', 'A', 50) as payment \gset
select set_eq(
  'select * from tests.nets(1)', $$ values ('Ansh', 0::numeric), ('A', 0), ('B', 0), ('C', 0) $$,
  'B pays 50: both are at 0'
);
select tests.pay(1, 'B', 'A', 20);
select set_eq(
  'select * from tests.nets(1)', $$ values ('Ansh', 0::numeric), ('A', -20), ('B', 20), ('C', 0) $$,
  'B pays 20 too much: now A owes B'
);
select tests.write('add_settlement', jsonb_build_object('group_id', tests.group_id(1), 'reverses_id', :'payment',
  'id', extensions.uuid_generate_v5(:'payment', 'reversal')));
select set_eq(
  'select * from tests.nets(1)', $$ values ('Ansh', 0::numeric), ('A', 30), ('B', -30), ('C', 0) $$,
  'the 50 are undone: a payment and its undo are zero together'
);
select tests.write('save_expense', jsonb_build_object('group_id', tests.group_id(1), 'id', :'taxi',
  'deleted', true));
select set_eq(
  'select * from tests.nets(1)', $$ values ('Ansh', 0::numeric), ('A', -20), ('B', 20), ('C', 0) $$,
  'a deleted expense does not count, but the payments for it stay'
);

-- docs/DESIGN.md, section 8. ------------------------------------------------------------------------------

select tests.new_group(2, 'Lisbon Trip 2026', '{Lena, Priya, Jonas}');
select tests.expense(2, total, payer, jsonb_build_object('Ansh', total / 4, 'Lena', total / 4, 'Priya', total / 4,
  'Jonas', total / 4))
from (values (9600, 'Ansh'), (1280, 'Ansh'), (13960, 'Ansh'), (1560, 'Jonas')) as expenses (total, payer);
select set_eq(
  'select * from tests.nets(2)',
  $$ values ('Ansh', 18240::numeric), ('Lena', -6600), ('Priya', -6600), ('Jonas', -5040) $$,
  'Lisbon: Ansh is owed 182.40, by Lena 66.00, Priya 66.00 and Jonas 50.40'
);
select tests.new_group(3, 'Friday Football', '{Max}');
select tests.expense(3, 3600, 'Ansh', '{"Ansh": 2400, "Max": 1200}');
select tests.new_group(4, 'Flat 3B', '{Sofia}');
select tests.expense(4, 9240, 'Sofia', '{"Ansh": 4620, "Sofia": 4620}');
select is(
  (select sum(net) from generate_series(2, 4) as number cross join lateral tests.nets(number) where name = 'Ansh'),
  14820::numeric, 'overall Ansh is owed 148.20'
);
select tests.pay(2, 'Lena', 'Ansh', 6600);
select set_eq(
  'select * from tests.nets(2)',
  $$ values ('Ansh', 11640::numeric), ('Lena', 0), ('Priya', -6600), ('Jonas', -5040) $$, 'Lena settles up'
);

-- Somebody who left still has a line. The largest amounts do not overflow anything.
select tests.write('remove_group_member', jsonb_build_object('group_id', tests.group_id(2),
  'id', tests.member(2, 'Lena')));
select results_eq(
  $$ select net from tests.nets(2) where name = 'Lena' $$, 'values (0::numeric)', 'Lena left with 0'
);
select tests.expense(4, 1000000000000, 'Ansh', '{"Sofia": 1000000000000}') from generate_series(1, 3);
select results_eq(
  $$ select net from tests.nets(4) where name = 'Ansh' $$, 'values (2999999995380::numeric)', 'large amounts'
);

-- Many random changes. --------------------------------------------------------------------------------------

reset role;
-- What every member paid and owes, kept by the test itself. source is the expense or the payment.
create table tests.ledger (source uuid not null, kind text not null, member_id uuid not null, amount numeric not null);

-- Cuts a total into parts of 0 or more for some people of a group, in a random order.
create function tests.random_parts(p_group int, p_total bigint, p_people int)
returns table (member_id uuid, amount bigint)
language plpgsql
as $$
declare
  v_rest bigint := p_total;
  v_left int := p_people;
begin
  for member_id in
    select m.id from public.group_members m where m.group_id = tests.group_id(p_group) order by random() limit p_people
  loop
    v_left := v_left - 1;
    amount := case when v_left = 0 then v_rest else random(0, v_rest) end;
    v_rest := v_rest - amount;
    return next;
  end loop;
end
$$;
-- New, changed and deleted expenses, payments and undos, all through the functions of the API.
create function tests.random_history(p_group int, p_steps int) returns void
language plpgsql security definer
as $$
declare
  v_id uuid;
  v_kind text;
  v_total bigint;
  v_payers jsonb;
  v_splits jsonb;
begin
  for step in 1..p_steps loop
    v_total := (array[random(1, 9), random(1, 100000), 1000000000000 - random(0, 9)])[random(1, 3)];
    v_kind := (array['new', 'new', 'new', 'new', 'change', 'delete', 'payment', 'payment', 'undo'])[random(1, 9)];
    v_id := gen_random_uuid();
    if v_kind in ('change', 'delete') then
      select source into v_id from tests.ledger where kind = 'expense' order by random(), source limit 1;
    elsif v_kind = 'undo' then
      select source into v_id from tests.ledger
      where kind = 'payment'
        and extensions.uuid_generate_v5(source, 'reversal') not in (select source from tests.ledger)
      order by random(), source limit 1;
    end if;
    continue when v_id is null;

    if v_kind in ('new', 'change') then
      delete from tests.ledger where source = v_id;
      select jsonb_agg(jsonb_build_object('member_id', member_id, 'paid_minor', amount)) into v_payers
      from tests.random_parts(p_group, v_total, random(1, 3));
      select jsonb_agg(jsonb_build_object('member_id', member_id, 'owed_minor', amount, 'weight', null)) into v_splits
      from tests.random_parts(p_group, v_total, random(1, 6));
      perform tests.write('save_expense', jsonb_build_object('id', v_id, 'group_id', tests.group_id(p_group),
        'description', 'x', 'total_minor', v_total, 'currency', 'EUR', 'split_method', 'exact',
        'expense_date', '2026-12-20', 'payers', v_payers, 'splits', v_splits));
      insert into tests.ledger
      select v_id, 'expense', (payer ->> 'member_id')::uuid, (payer ->> 'paid_minor')::numeric
      from jsonb_array_elements(v_payers) as payer
      union all
      select v_id, 'expense', (split ->> 'member_id')::uuid, -(split ->> 'owed_minor')::numeric
      from jsonb_array_elements(v_splits) as split;
    elsif v_kind = 'delete' then
      delete from tests.ledger where source = v_id;
      perform tests.write('save_expense', jsonb_build_object('id', v_id, 'group_id', tests.group_id(p_group),
        'deleted', true));
    elsif v_kind = 'payment' then
      insert into tests.ledger
      select v_id, 'payment', member_id, case row_number() over () when 1 then v_total else -v_total end
      from tests.random_parts(p_group, 0, 2);
      perform tests.write('add_settlement', jsonb_build_object('id', v_id, 'group_id', tests.group_id(p_group),
        'from_member', (select member_id from tests.ledger where source = v_id and amount > 0),
        'to_member', (select member_id from tests.ledger where source = v_id and amount < 0),
        'amount_minor', v_total, 'currency', 'EUR', 'method', 'cash', 'settled_on', '2026-12-21'));
    else
      insert into tests.ledger
      select extensions.uuid_generate_v5(v_id, 'reversal'), 'undo', member_id, -amount
      from tests.ledger where source = v_id;
      perform tests.write('add_settlement', jsonb_build_object('group_id', tests.group_id(p_group),
        'id', extensions.uuid_generate_v5(v_id, 'reversal'), 'reverses_id', v_id));
    end if;
  end loop;
end
$$;
grant execute on function tests.random_history(int, int) to authenticated;

select tests.login(:'ansh');
select tests.new_group(5, 'Random', '{A, B, C, D, E}');
select setseed(0.5);
select tests.random_history(5, 300);
reset role;
select ok(
  (select count(*) from public.expenses where group_id = tests.group_id(5) and deleted_at is not null) > 9
    and (select count(*) from public.settlements where group_id = tests.group_id(5) and reverses_id is not null) > 9
    and (select count(*) from public.expenses e where group_id = tests.group_id(5) and deleted_at is null
      and (select count(*) from public.expense_payers where expense_id = e.id) > 1) > 9,
  'the random changes include deleted expenses, undos and several payers'
);
select set_eq(
  'select member_id, net_minor from private.group_nets(tests.group_id(5))',
  $$
    select m.id, coalesce(sum(l.amount), 0) from public.group_members m
    left join tests.ledger l on l.member_id = m.id where m.group_id = tests.group_id(5) group by m.id
  $$,
  'after 300 random changes every net is what the test has added up itself'
);
select isnt(
  (select max(abs(net_minor)) from private.group_nets(tests.group_id(5))), 0::numeric, 'and they are not all zero'
);

-- 9,010 payments of the largest size, one of them 1 smaller. That is more than apps can count (2^53 - 1), but the
-- server decides who may leave.
insert into public.settlements (id, group_id, from_member, to_member, amount_minor, currency, method, settled_on,
  created_by, rev)
select gen_random_uuid(), tests.group_id(3), tests.member(3, 'Ansh'), tests.member(3, 'Max'), amount, 'EUR', 'cash',
  '2026-12-21', :'ansh', 1
from generate_series(1, 9010) as n cross join lateral (select 1000000000000 - (n = 1)::int as amount) as payment;
select set_eq(
  'select * from tests.nets(3)',
  $$ values ('Ansh', 9010000000001199::numeric), ('Max', -9010000000001199) $$,
  'the server stays exact beyond the limit of the apps'
);

select is(
  (select count(distinct group_id) from public.group_members where created_at = now()), 5::bigint,
  'all five groups are checked here:'
);
select is_empty(
  'select number, sum(net) from generate_series(1, 5) as number cross join lateral tests.nets(number)
    group by number having sum(net) <> 0',
  'the nets of each group are zero together'
);

select * from finish();
rollback;
