-- add_settlement: payments, which are only ever added, and undoing them.
begin;
\ir support/helpers.psql
select plan(101);

select tests.create_user('ana@example.com', 'Ana Silva', 'a11a0000-0000-4000-8000-000000000001') as ana \gset
select tests.create_user('ben@example.com', 'Ben Roth', 'b0b00000-0000-4000-8000-000000000002') as ben \gset
select tests.create_user('cleo@example.com', 'Cleo Marin') as cleo \gset
\set trip 60000000-0000-4000-8000-000000000003
\set home 61000000-0000-4000-8000-000000000000
\set payment d0000000-0000-4000-8000-000000000005
\set tom 70000000-0000-4000-8000-000000000001

-- Adds a payment of the trip: by default 15.00 from Ben to Ana, with these changes.
create function tests.payload(p_changes jsonb) returns jsonb language sql
as $$
  select '{"id": "d0000000-0000-4000-8000-000000000005", "group_id": "60000000-0000-4000-8000-000000000003",
    "from_member": "3cd922ad-efeb-5cb7-ab1e-266b5834763a", "to_member": "d5089821-ec6e-5ec3-a97c-3512e2c1324b",
    "amount_minor": 1500, "currency": "EUR", "method": "cash", "note": "Dinner", "settled_on": "2026-12-21"}'
    || p_changes
$$;
create function tests.pay(p_changes jsonb default '{}') returns jsonb language sql
as $$ select tests.write('add_settlement', tests.payload(p_changes)) $$;
-- Undoes a payment, by default with the id that both sides compute.
create function tests.undo(p_payment uuid, p_changes jsonb default '{}') returns jsonb language sql
as $$
  select tests.write('add_settlement', jsonb_build_object('id', extensions.uuid_generate_v5(p_payment, 'reversal'),
    'group_id', '60000000-0000-4000-8000-000000000003', 'reverses_id', p_payment) || p_changes)
$$;
create function tests.group_rev() returns bigint language sql
as $$ select rev from public.groups where id = '60000000-0000-4000-8000-000000000003' $$;
-- What the signed-in user gets for a payment and for an undo.
create function tests.refused(p_key text, p_who text) returns setof text language sql
as $$
  select throws_ok(statement, 'PT403', p_key, format('%s cannot %s', p_who, what))
  from (values
    ($q$ select tests.pay('{"id": "d0000000-0000-4000-8000-000000000009"}') $q$, 'add a payment'),
    ($q$ select tests.pay() $q$, 'ask for a payment that is there'),
    ($q$ select tests.undo('d0000000-0000-4000-8000-000000000006') $q$, 'undo one')
  ) as writes (statement, what)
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

-- A payment. ------------------------------------------------------------------------------------------

select tests.login(:'ana');
select is(
  tests.pay('{"note": " Dinner 😀 "}'), '{"status": "ok", "rev": 4}',
  'a payment gets the next number of the group. Ana can record it for Ben'
);
select results_eq(
  'select id, group_id, from_member, to_member, amount_minor, currency::text, method, note, settled_on,
    reverses_id, created_by, rev, created_at from public.settlements',
  format($$ values (%L::uuid, %L::uuid, '3cd922ad-efeb-5cb7-ab1e-266b5834763a'::uuid,
    'd5089821-ec6e-5ec3-a97c-3512e2c1324b'::uuid, 1500::bigint, 'EUR', 'cash', 'Dinner 😀', '2026-12-21'::date,
    null::uuid, %L::uuid, 4::bigint, now()) $$, :'payment', :'trip', :'ana'),
  'it is stored as sent, without spaces around the note'
);
select is(tests.group_rev(), 4::bigint, 'the group has the same number');
select is(
  tests.pay(change || jsonb_build_object('id', gen_random_uuid())) ->> 'status', 'ok', what
)
from (values
  ('{"from_member": "70000000-0000-4000-8000-000000000001", "to_member": "3cd922ad-efeb-5cb7-ab1e-266b5834763a"}'
    ::jsonb, 'between two other people, one without an account'),
  ('{"amount_minor": 1000000000000}', 'any amount, also more than the debt'),
  ('{"note": null, "method": "upi"}', 'without a note, by upi'),
  ('{"method": "bank"}', 'by bank'), ('{"method": "paypal"}', 'by paypal'), ('{"method": "other"}', 'in another way')
) as good (change, what);
select is(
  tests.write('add_settlement',
    tests.payload('{"id": "d0000000-0000-4000-8000-000000000006"}') - 'note') ->> 'status',
  'ok', 'the note can be missing'
);
select is(tests.group_rev(), 11::bigint, 'each one raised the number by one');

-- What cannot be saved. ---------------------------------------------------------------------------------

select throws_ok(
  format('select tests.pay(%L)', '{"id": "d0000000-0000-4000-8000-000000000009"}' || payload::jsonb),
  'PT422', 'invalid_payload', 'refused: ' || what
)
from (values
  ('{"id": null}', 'no id'),
  ('{"id": "11cd1c44-6d0c-5c5a-a5c0-0a3a7a5b0a11"}', 'an id that is not random'),
  ('{"id": "37f2cb5f-92f0-5fb3-a426-87cee448f39f"}', 'the id of the undo of a payment'),
  ('{"group_id": null}', 'no group'),
  ('{"from_member": null}', 'nobody who pays'),
  ('{"from_member": "Ben"}', 'a name as the one who pays'),
  ('{"to_member": null}', 'nobody who gets it'),
  ('{"to_member": "3cd922ad-efeb-5cb7-ab1e-266b5834763a"}', 'a payment to oneself'),
  ('{"amount_minor": null}', 'no amount'),
  ('{"amount_minor": 0}', 'an amount of 0'),
  ('{"amount_minor": -1500}', 'an amount below 0'),
  ('{"amount_minor": 0.5}', 'half a cent'),
  ('{"amount_minor": "1500"}', 'a text as the amount'),
  ('{"amount_minor": 1000000000001}', 'an amount above 10^12'),
  ('{"currency": null}', 'no currency'),
  ('{"currency": "XXX"}', 'a currency nobody can pay with'),
  ('{"method": null}', 'no method'),
  ('{"method": "Cash"}', 'an unknown method'),
  ('{"note": ""}', 'an empty note'),
  ('{"note": "Din\nner"}', 'a note with a line break'),
  (jsonb_build_object('note', repeat('x', 201))::text, 'a note of 201 characters'),
  ('{"note": 5}', 'a number as the note'),
  ('{"settled_on": null}', 'no day'),
  ('{"settled_on": "2026-02-30"}', 'a day that does not exist'),
  ('{"settled_on": "yesterday"}', 'a day as a word'),
  ('{"reverses_id": null}', 'null as the payment to undo'),
  ('{"reverses_id": "d0000000-0000-4000-8000-000000000005"}', 'an undo with all the other keys'),
  ('{"created_by": "b0b00000-0000-4000-8000-000000000002"}', 'another author'),
  ('{"rev": 100}', 'a number'),
  ('{"deleted": true}', 'a deletion')
) as bad (payload, what);
select throws_ok(
  format('select tests.write(%L, %L)', 'add_settlement',
    tests.payload('{"id": "d0000000-0000-4000-8000-000000000009"}') - key),
  'PT422', 'invalid_payload', format('refused: %s is missing', key)
)
from unnest(array['id', 'group_id', 'from_member', 'to_member', 'amount_minor', 'currency', 'method', 'settled_on'])
  as key;

-- Tom leaves the group for the next checks. The first reason in the list of the contract is the answer.
reset role;
update public.group_members set deleted_at = now() where id = :'tom';
select tests.login(:'ana');
select throws_ok(
  format('select tests.pay(%L)', '{"id": "d0000000-0000-4000-8000-000000000009"}' || payload::jsonb),
  state, key, format('%s: %s', key, what)
)
from (values
  ('{"rev": 1, "currency": "USD"}', 'PT422', 'invalid_payload', 'before the currency'),
  ('{"currency": "USD"}', 'PT409', 'currency_mismatch', 'another currency'),
  ('{"currency": "USD", "from_member": "70000000-0000-4000-8000-000000000003"}', 'PT409', 'currency_mismatch',
    'before an unknown member'),
  ('{"from_member": "70000000-0000-4000-8000-000000000003"}', 'PT404', 'member_not_found',
    'somebody from another group'),
  ('{"from_member": "70000000-0000-4000-8000-000000000001",
    "to_member": "70000000-0000-4000-8000-000000000009"}', 'PT404', 'member_not_found',
    'somebody who does not exist, before somebody who left'),
  ('{"from_member": "70000000-0000-4000-8000-000000000001"}', 'PT409', 'member_left', 'from somebody who left'),
  ('{"to_member": "70000000-0000-4000-8000-000000000001"}', 'PT409', 'member_left', 'to somebody who left')
) as bad (payload, state, key, what);
select is(tests.group_rev(), 11::bigint, 'nothing of all this changed the number of the group');

-- The same payment again. ---------------------------------------------------------------------------------

select is(tests.pay(), '{"status": "ok", "rev": 4}', 'a payment that is there: ok, with its number');
select is(
  tests.pay('{"amount_minor": 1, "currency": "USD", "from_member": null, "whatever": 1}'),
  '{"status": "ok", "rev": 4}', 'whatever the payload says'
);
select results_eq(
  format('select amount_minor, rev from public.settlements where id = %L', :'payment'),
  'values (1500::bigint, 4::bigint)', 'and it stays as it is'
);
select throws_ok(
  format('select tests.pay(%L)', '{"group_id": "61000000-0000-4000-8000-000000000000"}'),
  'PT422', 'invalid_payload', 'the id of a payment in another group is refused, before the wrong currency'
);
select is(tests.group_rev(), 11::bigint, 'none of them changed the number of the group');

-- Undo. -----------------------------------------------------------------------------------------------

select tests.login(:'ben');
select is(tests.undo(:'payment'), '{"status": "ok", "rev": 12}', 'any member can undo a payment');
select results_eq(
  format('select id, from_member, to_member, amount_minor, currency::text, method, note, settled_on, created_by,
    rev from public.settlements where reverses_id = %L', :'payment'),
  format($$ values ('37f2cb5f-92f0-5fb3-a426-87cee448f39f'::uuid, 'd5089821-ec6e-5ec3-a97c-3512e2c1324b'::uuid,
    '3cd922ad-efeb-5cb7-ab1e-266b5834763a'::uuid, 1500::bigint, 'EUR', 'cash', null::text, '2026-12-21'::date,
    %L::uuid, 12::bigint) $$, :'ben'),
  'the server copies the payment in the other direction, without the note'
);
select results_eq(
  format('select amount_minor, note, rev from public.settlements where id = %L', :'payment'),
  $$ values (1500::bigint, 'Dinner 😀', 4::bigint) $$, 'the payment itself does not change'
);
select tests.login(:'ana');
select is(tests.undo(:'payment'), '{"status": "ok", "rev": 12}', 'the second undo gets the row of the first');
select is(tests.group_rev(), 12::bigint, 'and changes nothing');
select throws_ok(statement, state, key, format('%s: %s', key, what))
from (values
  ($$ select tests.undo('d0000000-0000-4000-8000-000000000009') $$, 'PT404', 'payment_not_found',
    'an undo that arrives before its payment'),
  ($$ select tests.undo('d0000000-0000-4000-8000-000000000006',
    '{"group_id": "61000000-0000-4000-8000-000000000000"}') $$, 'PT404', 'payment_not_found',
    'a payment of another group'),
  ($$ select tests.undo('37f2cb5f-92f0-5fb3-a426-87cee448f39f') $$, 'PT422', 'invalid_payload',
    'the undo of an undo'),
  ($$ select tests.undo('d0000000-0000-4000-8000-000000000006',
    '{"id": "d0000000-0000-4000-8000-000000000009"}') $$, 'PT422', 'invalid_payload', 'an undo with a random id'),
  ($$ select tests.undo('d0000000-0000-4000-8000-000000000006',
    '{"id": "11cd1c44-6d0c-5c5a-a5c0-0a3a7a5b0a11"}') $$, 'PT422', 'invalid_payload', 'an undo with another id'),
  ($$ select tests.undo('d0000000-0000-4000-8000-000000000006', '{"amount_minor": 1}') $$,
    'PT422', 'invalid_payload', 'an undo with an amount'),
  ($$ select tests.undo('d0000000-0000-4000-8000-000000000006', '{"reverses_id": "payment"}') $$,
    'PT422', 'invalid_payload', 'a word as the payment')
) as bad (statement, state, key, what);

-- With Tom, who left.
select id as with_tom from public.settlements where from_member = :'tom' \gset
select throws_ok(
  format('select tests.undo(%L)', :'with_tom'), 'PT409', 'member_left',
  'a payment of somebody who left cannot be undone'
);
reset role;
update public.group_members set deleted_at = null where id = :'tom';
select tests.login(:'ana');
select is(tests.undo(:'with_tom') ->> 'status', 'ok', 'only after they were added again');

-- Whose group it is. ------------------------------------------------------------------------------------

select tests.login(:'cleo');
select tests.refused('not_a_member', 'a stranger');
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
  $$ select tests.write('add_settlement', '{}') $$, '42501', 'permission denied for schema api',
  'somebody who is not signed in cannot add a payment'
);

-- Repeated and late requests. ---------------------------------------------------------------------------

select tests.login(:'ana');
\set transfer '{"id": "d0000000-0000-4000-8000-000000000007"}'
select tests.write('add_settlement', tests.payload(:'transfer'),
  p_op => '0b000000-0000-4000-8000-000000000001', p_seq => 1000) as answer \gset
select is(
  tests.write('add_settlement', tests.payload('{"id": "d0000000-0000-4000-8000-000000000008"}'),
    p_op => '0b000000-0000-4000-8000-000000000001', p_seq => 1001),
  :'answer'::jsonb, 'a repeated request gets the first answer'
);
select is_empty(
  $$ select from public.settlements where id = 'd0000000-0000-4000-8000-000000000008' $$, 'and adds nothing'
);
select is(
  tests.write('add_settlement', tests.payload(:'transfer'), p_seq => 999) - 'status',
  :'answer'::jsonb - 'status', 'a late request gets the number of the payment'
);
select is(
  tests.write('add_settlement', tests.payload(:'transfer'), p_seq => 999) ->> 'status', 'stale', 'and is stale'
);
reset role;
truncate private.client_ops, private.device_counters;
select tests.login(:'ana');
select is(
  tests.write('add_settlement', tests.payload(:'transfer'),
    p_op => '0b000000-0000-4000-8000-000000000001', p_seq => 1000),
  :'answer'::jsonb, 'after 90 days too, a repeated payment is never added twice'
);
-- An undo that came too early works when it is sent again as it was.
select throws_ok(
  format('select tests.write(%L, %L, %L, 2000)', 'add_settlement', jsonb_build_object('group_id', :'trip',
    'id', extensions.uuid_generate_v5('d0000000-0000-4000-8000-000000000009', 'reversal'),
    'reverses_id', 'd0000000-0000-4000-8000-000000000009'), '0b000000-0000-4000-8000-000000000002'),
  'PT404', 'payment_not_found', 'an undo without its payment'
);
select tests.pay('{"id": "d0000000-0000-4000-8000-000000000009"}');
select is(
  tests.write('add_settlement', jsonb_build_object('group_id', :'trip',
    'id', extensions.uuid_generate_v5('d0000000-0000-4000-8000-000000000009', 'reversal'),
    'reverses_id', 'd0000000-0000-4000-8000-000000000009'), '0b000000-0000-4000-8000-000000000002', 2000)
    ->> 'status',
  'ok', 'works after the payment'
);

-- The rules of the table, for every later function that writes it. ----------------------------------------

reset role;
select throws_ok(
  format('insert into public.settlements (id, group_id, from_member, to_member, amount_minor, currency, method,
    settled_on, reverses_id, created_by, rev)
    select gen_random_uuid(), %s, %s, to_member, %s, %L, method, settled_on, %s, created_by, 99
    from public.settlements where id = %L', group_id, from_member, amount, 'EUR', reverses_id, :'payment'),
  state, null, 'refused: ' || what
)
from (values
  ('group_id', 'to_member', '1', 'null', '23514', 'a payment to oneself'),
  ('group_id', 'from_member', '0', 'null', '23514', 'a payment of 0'),
  ('group_id', 'from_member', '1', 'id', '23505', 'a second undo'),
  ('group_id', quote_literal('70000000-0000-4000-8000-000000000003'), '1', 'null', '23503',
    'a payment from somebody in another group'),
  (quote_literal('61000000-0000-4000-8000-000000000000'), 'from_member', '1', 'null', '23503',
    'a payment in a group of other people')
) as bad (group_id, from_member, amount, reverses_id, state, what);

select * from finish();
rollback;
