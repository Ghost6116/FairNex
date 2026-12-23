-- The write path of decision 0004, tested through save_profile, and the answer of sync_overview.
-- A test has only one session, so it can check the locks but not the waiting.
begin;
\ir support/helpers.psql
select plan(74);

select tests.create_user('anna@example.com', 'Anna') as anna \gset
select tests.create_user('ben@example.com', 'Ben') as ben \gset

-- Calls save_profile with short numbers in place of the ids of the request and the device.
create function tests.save(p_op int, p_seq bigint, p jsonb, p_device int default 1) returns jsonb
language sql
as $$
  select api.save_profile(
    lpad(p_op::text, 32, '0')::uuid, lpad(p_device::text, 32, '0')::uuid, p_seq, p
  )
$$;
grant execute on function tests.save(int, bigint, jsonb, int) to anon, authenticated;

-- The profile of the signed-in user, as the app gets it.
create function tests.me() returns jsonb language sql as $$ select api.sync_overview() -> 'me' $$;
grant execute on function tests.me() to authenticated;

-- What can be saved. ----------------------------------------------------------------------------------

select tests.login(:'anna');
select is(
  tests.save(1, 1, '{"display_name": " Anna Berg ", "default_currency": "EUR", "locale": "de"}'),
  '{"status": "ok", "rev": null}', 'all three fields can be saved'
);
select is(
  tests.me(),
  jsonb_build_object('id', :'anna', 'display_name', 'Anna Berg', 'avatar_path', null,
    'default_currency', 'EUR', 'locale', 'de', 'status', 'active'),
  'sync_overview returns them, the name without the spaces around it'
);
select tests.save(2, 2, '{"display_name": "Änne 😀"}');
select is(
  tests.me() - array['id', 'avatar_path', 'status'],
  '{"display_name": "Änne 😀", "default_currency": "EUR", "locale": "de"}',
  'a missing key means unchanged'
);
select tests.save(3, 3, '{"locale": null}');
select is(
  tests.me() - array['id', 'avatar_path', 'status'],
  '{"display_name": "Änne 😀", "default_currency": "EUR", "locale": null}',
  'null clears the language'
);
select is(tests.save(4, 4, '{}'), '{"status": "ok", "rev": null}', 'an empty change is fine');
select is(
  tests.save(5, 5, jsonb_build_object('display_name', repeat('😀', 50))) ->> 'status', 'ok',
  'a name of 50 characters is fine'
);
select tests.me() as before \gset

-- What cannot. ----------------------------------------------------------------------------------------

select throws_ok(
  format('select tests.save(6, 6, %L)', payload), 'PT422', 'invalid_payload', 'refused: ' || what
)
from (values
  ('{"display_name": null}', 'no name'),
  ('{"display_name": ""}', 'an empty name'),
  ('{"display_name": "   "}', 'a name of spaces'),
  ('{"display_name": "\u00a0"}', 'a name of a no-break space'),
  ('{"display_name": "An\nna"}', 'a name with a line break'),
  ('{"display_name": "Anna\u0007"}', 'a name with a control character'),
  (jsonb_build_object('display_name', repeat('x', 51))::text, 'a name of 51 characters'),
  ('{"display_name": "\u202eAnna"}', 'a name that turns the direction of the text'),
  ('{"display_name": 5}', 'a number as the name'),
  ('{"display_name": {"first": "Anna"}}', 'an object as the name'),
  ('{"default_currency": null}', 'no currency'),
  ('{"default_currency": "eur"}', 'a currency in small letters'),
  ('{"default_currency": "XXX"}', 'a currency nobody can pay with'),
  ('{"default_currency": "EU"}', 'a currency of two letters'),
  ('{"default_currency": "EURO"}', 'a currency of four letters'),
  ('{"default_currency": "EUR "}', 'a currency with a space'),
  ('{"locale": "German"}', 'a language that is not a code'),
  ('{"locale": ""}', 'an empty language'),
  ('{"display_name": "Eve", "status": "disabled"}', 'the status'),
  ('{"last_seen_at": "2026-12-23"}', 'the time of the last visit'),
  ('{"id": "00000000-0000-0000-0000-000000000001"}', 'another id'),
  ('{"avatar_path": "a.jpg"}', 'a picture (comes later)'),
  ('{"avatar_path": null}', 'removing a picture (comes later)'),
  ('{"nickname": "Anna"}', 'an unknown field'),
  ('["display_name"]', 'a list'),
  ('null', 'a JSON null'),
  (null, 'nothing')
) as bad (payload, what);

select throws_ok(
  format('select api.save_profile(%L, %L, %L, %L)', op, device, seq, '{}'),
  'PT422', 'invalid_payload', 'refused: ' || what
)
from (values
  (null, gen_random_uuid(), 1, 'no operation id'),
  (gen_random_uuid(), null, 1, 'no device id'),
  (gen_random_uuid(), gen_random_uuid(), null, 'no counter'),
  (gen_random_uuid(), gen_random_uuid(), -1, 'a negative counter')
) as bad (op, device, seq, what);

-- The spaces are cut off, so only the size can be the reason.
select throws_ok(
  $$ select tests.save(6, 6, jsonb_build_object('display_name', repeat(' ', 65536) || 'Anna')) $$,
  'PT422', 'invalid_payload', 'refused: more than 64 KB'
);
select is(tests.me(), :'before'::jsonb, 'nothing of all this was saved');
select is(
  tests.save(6, 6, jsonb_build_object('display_name', repeat(' ', 65000) || 'Anna')) ->> 'status', 'ok',
  'the same operation id works after a refusal, and just under 64 KB is fine'
);

-- Repeated and late requests. -------------------------------------------------------------------------

select is(
  tests.save(6, 7, '{"display_name": "Eve"}'), '{"status": "ok", "rev": null}',
  'a repeated operation gets the first answer'
);
select is(tests.me() ->> 'display_name', 'Anna', 'and changes nothing, even with another payload');

select tests.save(7, 10, '{"display_name": "Newer"}');
select is(
  tests.save(8, 9, '{"display_name": "Older"}'), '{"status": "stale", "rev": null}',
  'a request that is older than the last one of this device is late'
);
select is(tests.me() ->> 'display_name', 'Newer', 'and changes nothing');
select is(
  tests.save(8, 11, '{"display_name": "Older"}') ->> 'status', 'stale',
  'repeated, it gets the same answer'
);
select is(tests.save(9, 11, '{"locale": "en"}') ->> 'status', 'ok', 'a higher number is fine');
select is(tests.save(11, 11, '{}') ->> 'status', 'ok', 'so is the same one: only a lower one is late');
select is(tests.save(10, 1, '{}', 2) ->> 'status', 'ok', 'another device has its own numbers');

select tests.login(:'ben');
select is(
  tests.save(7, 1, '{"display_name": "Benny"}') ->> 'status', 'ok',
  'another person has their own operation ids and numbers'
);
select is(tests.me() ->> 'display_name', 'Benny', 'so this one was saved');

-- The daily limit. ------------------------------------------------------------------------------------

reset role;
select is(
  (select writes from private.daily_writes where user_id = :'anna'), 11,
  'repeated and refused requests do not count'
);
update private.daily_writes set writes = 1999 where user_id = :'anna';

select tests.login(:'anna');
select is(tests.save(20, 20, '{}') ->> 'status', 'ok', 'write 2,000 of a day is fine');
select throws_ok(
  $$ select tests.save(21, 21, '{}') $$, 'PT429', 'daily_limit', 'write 2,001 is refused'
);
select is(tests.save(20, 20, '{}') ->> 'status', 'ok', 'a repeated request still gets its answer');

reset role;
update private.daily_writes set day = day - 1 where user_id = :'anna';
select tests.login(:'anna');
select is(tests.save(21, 21, '{}') ->> 'status', 'ok', 'the next day starts again');

-- Who may write and read. -----------------------------------------------------------------------------

select throws_ok(
  $$ select private.begin_write(gen_random_uuid(), gen_random_uuid(), 1, '{}') $$, '42501', null,
  'the steps of the write path cannot be called alone'
);
select throws_ok(
  'select from private.sync_state', '42501', null, 'nor can the private tables be read'
);

reset role;
update public.profiles set status = 'disabled' where id = :'anna';
select tests.login(:'anna');
select throws_ok(
  $$ select tests.save(30, 30, '{}') $$, 'PT403', 'account_disabled', 'a disabled account cannot write'
);
select is(tests.me() ->> 'status', 'disabled', 'but sees that it is disabled');

select set_config('request.jwt.claims', '{"role": "authenticated"}', true);
select throws_ok(
  $$ select tests.save(31, 31, '{}') $$, 'PT401', 'not_signed_in', 'a token without a user cannot write'
);

select tests.login_anon();
select throws_ok(
  $$ select tests.save(32, 32, '{}') $$, '42501', 'permission denied for schema api',
  'somebody who is not signed in cannot write'
);
select throws_ok(
  'select api.sync_overview()', '42501', 'permission denied for schema api',
  'nor ask for the overview'
);

-- What groups and expenses need, and the profile does not use. ------------------------------------------

reset role;
select set_config(
  'request.jwt.claims',
  json_build_object('sub', tests.create_user('cleo@example.com', 'Cleo'))::text, true
);

-- True when this transaction holds a lock on the profile. Cleo has not written yet.
create function tests.is_locked() returns boolean
language sql
as $$
  select xmax::text = (txid_current() % 4294967296)::text from public.profiles where id = auth.uid()
$$;
select is(tests.is_locked(), false, 'nobody holds the profile');
select is(
  private.begin_write(lpad('40', 32, '0')::uuid, gen_random_uuid(), 1, '{"number": 1e131071}'),
  null, 'a new request goes on. Its size is not that of its text, which would take a lot of memory'
);
select is(tests.is_locked(), true, 'until the write is done, the account cannot be disabled or deleted');
select is(
  private.finish_write(lpad('40', 32, '0')::uuid, 'gone', 7), '{"status": "gone", "rev": 7}',
  'the answer holds the number of the row'
);
select is(
  private.begin_write(lpad('40', 32, '0')::uuid, gen_random_uuid(), 1, '{}'),
  '{"status": "gone", "rev": 7}', 'a repeated request gets the same number'
);
select is(
  private.accept_counter(lpad('1', 32, '0')::uuid, lpad(row_number, 32, '0')::uuid, seq), accepted, what
)
from (values
  (1, '1', 5, true, 'a device writes to one row'),
  (2, '2', 1, true, 'another row has its own numbers'),
  (3, '1', 4, false, 'an older request for the first row is late')
) as writes (step, row_number, seq, accepted, what)
order by step;

-- The number that changes after a backup is restored. --------------------------------------------------

reset role;
update private.sync_state set epoch = 7;
select tests.login(:'ben');
select is(api.sync_overview() -> 'epoch', '7', 'sync_overview returns the epoch');
reset role;
select throws_ok(
  'insert into private.sync_state default values', '23505', null, 'there is only one epoch'
);

-- Cleaning up. ----------------------------------------------------------------------------------------

truncate private.client_ops, private.device_counters, private.daily_writes;
insert into private.client_ops (user_id, op_id, status, created_at)
select :'anna', gen_random_uuid(), 'ok', now() - age from unnest(array[interval '91 days', '89 days']) age;
insert into private.device_counters (user_id, device_id, row_id, last_seq, updated_at)
select :'anna', gen_random_uuid(), :'anna', 1, now() - age
from unnest(array[interval '91 days', '89 days']) age;
insert into private.daily_writes (user_id, day, writes)
select :'anna', current_date - age, 1 from unnest(array[91, 89]) age;

select private.purge_sync_log();
select results_eq(
  $$
    select 'client_ops', count(*), min(created_at) > now() - interval '90 days' from private.client_ops
    union all
    select 'device_counters', count(*), min(updated_at) > now() - interval '90 days'
    from private.device_counters
    union all
    select 'daily_writes', count(*), min(day) > current_date - 90 from private.daily_writes
  $$,
  $$ values ('client_ops', 1::bigint, true), ('device_counters', 1, true), ('daily_writes', 1, true) $$,
  'rows older than 90 days are deleted, newer ones stay'
);
select results_eq(
  $$ select command, username::text, active from cron.job where jobname = 'purge-sync-log' $$,
  $$ values ('select private.purge_sync_log()', 'postgres', true) $$,
  'a scheduled job does this'
);

select * from finish();
rollback;
