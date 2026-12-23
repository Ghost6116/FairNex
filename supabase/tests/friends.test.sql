-- request_friend, answer_friend_request and remove_friend, the hidden group of two friends, and what sync_overview
-- says about it. Friends as members of a group are in friends_in_groups.test.sql.
begin;
\ir support/helpers.psql
select plan(149);

select tests.create_user('ana@example.com', 'Ana Silva', 'a11a0000-0000-4000-8000-000000000001') as ana \gset
select tests.create_user('ben@example.com', 'Ben Roth', 'b0b00000-0000-4000-8000-000000000002') as ben \gset
select tests.create_user('cleo@example.com', 'Cleo Marin', 'c1e00000-0000-4000-8000-000000000009') as cleo \gset
select tests.create_user('dan@example.com', 'Dan', 'da000000-0000-4000-8000-000000000004') as dan \gset
\set pair 4264b7ab-a6df-5ff4-8e14-f2f6648c01db

create function tests.ask(p_email text) returns jsonb language sql
as $$ select tests.write('request_friend', jsonb_build_object('email', p_email)) $$;
create function tests.answer(p_id uuid, p_accept boolean) returns jsonb language sql
as $$ select tests.write('answer_friend_request', jsonb_build_object('id', p_id, 'accept', p_accept)) $$;
create function tests.remove(p_id uuid) returns jsonb language sql
as $$ select tests.write('remove_friend', jsonb_build_object('id', p_id)) $$;
-- The id of the last request to an address, also one that the signed-in user cannot see.
create function tests.request(p_from uuid, p_email text) returns uuid language sql security definer
as $$ select id from public.friendships where user_id = p_from and invited_email = p_email $$;
-- What the signed-in user gets, in one line: "friends / addresses I asked / people who asked me".
create function tests.people() returns text language sql
as $$
  select concat_ws(' / ',
    (select coalesce(string_agg(f ->> 'name', ', ' order by f ->> 'name'), '-')
      from jsonb_array_elements(api.sync_overview() -> 'friends') as f),
    (select coalesce(string_agg(coalesce(split_part(r ->> 'email', '@', 1), '?'), ', ' order by r ->> 'email'), '-')
      from jsonb_array_elements(api.sync_overview() -> 'outgoing_requests') as r),
    (select coalesce(string_agg(r ->> 'name', ', ' order by r ->> 'name'), '-')
      from jsonb_array_elements(api.sync_overview() -> 'incoming_requests') as r))
$$;
-- A row as the signed-in user can read it, with the marks that Postgres leaves in it.
create function tests.traces(p_id uuid) returns text language sql
as $$ select concat_ws(' ', xmin, xmax, ctid, f) from public.friendships f where id = p_id $$;
-- The open requests of the signed-in user, complete.
create function tests.outgoing() returns jsonb language sql
as $$
  select jsonb_agg(r order by r ->> 'id') from jsonb_array_elements(api.sync_overview() -> 'outgoing_requests') as r
$$;
grant execute on all functions in schema tests to authenticated;

-- Asking. ---------------------------------------------------------------------------------------------

select tests.login(:'ana');
select is(tests.people(), '- / - / -', 'nobody is there at the beginning');
select is(
  tests.ask(address), '{"status": "ok", "rev": null}', 'the same answer for ' || what
)
from (values
  ('  Ben@Example.com ', 'an address with an account'),
  ('nobody@example.com', 'an address without one')
) as asked (address, what);
select is(
  (select jsonb_agg(r - array['id', 'created_at'] order by r ->> 'email')
    from jsonb_array_elements(api.sync_overview() -> 'outgoing_requests') as r),
  '[{"email": "ben@example.com"}, {"email": "nobody@example.com"}]',
  'both are in the list, in small letters and without spaces'
);
select set_eq(
  $$ select jsonb_object_keys(r) from jsonb_array_elements(api.sync_overview() -> 'outgoing_requests') as r $$,
  array['id', 'email', 'created_at'], 'an open request says nothing else'
);
select is(
  (select count(distinct to_jsonb(f) - array['id', 'invited_email']) from public.friendships f), 1::bigint,
  'nor do the rows differ in anything but the address'
);
select tests.request(:'ana', 'ben@example.com') as ana_ben \gset
select is(tests.ask('BEN@example.com'), '{"status": "ok", "rev": null}', 'asking again is fine');
select is(tests.request(:'ana', 'ben@example.com'), :'ana_ben'::uuid, 'and changes nothing');
reset role;
select is(
  (select format('%s of %s', friend_requests, writes) from private.daily_writes where user_id = :'ana'), '2 of 3',
  'nor does it count as a new request'
);

select tests.login(:'ana');
select throws_ok(
  format('select tests.write(%L, %L)', 'request_friend', payload), 'PT422', 'invalid_payload', 'refused: ' || what
)
from (values
  ('{}', 'no address'),
  ('{"email": null}', 'null'),
  ('{"email": 1e131071}', 'a number'),
  ('{"email": ["lena@example.com"]}', 'a list'),
  ('{"email": "  "}', 'spaces'),
  ('{"email": "lena"}', 'a name'),
  ('{"email": "@example.com"}', 'nothing before the @'),
  ('{"email": "lena@"}', 'nothing after it'),
  ('{"email": "lena@home@example.com"}', 'two of them'),
  ('{"email": "lena marin@example.com"}', 'a space inside'),
  ('{"email": "lena@example.com\n"}', 'a line break at the end'),
  ('{"email": " ANA@example.com"}', 'the own address'),
  (jsonb_build_object('email', repeat('x', 243) || '@example.com')::text, '255 characters'),
  ('{"email": "lena@example.com", "name": "Lena"}', 'another key')
) as bad (payload, what);
select is(
  tests.ask(repeat('x', 242) || '@example.com') ->> 'status', 'ok', '254 characters are fine'
);
select tests.remove(tests.request(:'ana', repeat('x', 242) || '@example.com'));

-- Who sees a request. -----------------------------------------------------------------------------------

reset role;
update public.profiles set avatar_path = 'ana.jpg' where id = :'ana';
select tests.login(:'ben');
select is(
  api.sync_overview() - array['epoch', 'me'],
  jsonb_build_object('groups', '[]'::jsonb, 'friends', '[]'::jsonb, 'outgoing_requests', '[]'::jsonb,
    'incoming_requests', jsonb_build_array(jsonb_build_object('id', :'ana_ben', 'user_id', :'ana',
      'name', 'Ana Silva', 'avatar_path', 'ana.jpg', 'created_at', now()))),
  'Ben sees who asked, and no address'
);
select is_empty('select from public.friendships', 'he cannot read the row itself');
select tests.login(:'cleo');
select is(tests.people(), '- / - / -', 'nobody else sees it');
select is_empty('select from public.friendships', 'nor the row');

reset role;
update auth.users set email_confirmed_at = null where id = :'ben';
select tests.login(:'ben');
select is(tests.people(), '- / - / -', 'an address that is not confirmed counts for nothing');
select is(tests.answer(:'ana_ben', true) ->> 'status', 'gone', 'not for the answer either');
reset role;
update auth.users set email_confirmed_at = now() where id = :'ben';
update public.profiles set status = 'disabled' where id = :'ana';
select tests.login(:'ben');
select is(tests.people(), '- / - / -', 'somebody whose account is disabled does not show up');
select is(tests.answer(:'ana_ben', true) ->> 'status', 'gone', 'and cannot be answered');
reset role;
update public.profiles set status = 'active' where id = :'ana';
select tests.create_user('nobody@example.com', 'Nora') as nora \gset
select tests.login(:'nora');
select is(tests.people(), '- / - / Ana Silva', 'whoever signs up later sees the request then');

-- Declining. ------------------------------------------------------------------------------------------

-- A new one, because the answers above have left their marks.
select tests.login(:'ana');
select tests.remove(:'ana_ben');
select tests.ask('ben@example.com');
select tests.request(:'ana', 'ben@example.com') as ana_ben \gset
select concat(tests.traces(:'ana_ben'), api.sync_overview()) as before \gset
select tests.login(:'ben');
select is(tests.people(), '- / - / Ana Silva', 'Ben has a request');
select is(tests.answer(:'ana_ben', false), '{"status": "ok", "rev": null}', 'Ben declines');
select is(tests.people(), '- / - / -', 'and does not see it any more');
select is(tests.answer(:'ana_ben', false) ->> 'status', 'ok', 'declining twice is fine');
select tests.login(:'ana');
select is(
  concat(tests.traces(:'ana_ben'), api.sync_overview()), :'before',
  'for Ana nothing has changed, not even the marks of a lock in the row'
);
select tests.remove(:'ana_ben');
select is(tests.ask('ben@example.com') ->> 'status', 'ok', 'she can withdraw it and ask again');
select tests.request(:'ana', 'ben@example.com') as ana_ben \gset
select tests.login(:'ben');
select is(tests.people(), '- / - / -', 'but he does not see a new one either');

-- The way back: the one who declined asks.
select tests.ask('ana@example.com');
select tests.request(:'ben', 'ana@example.com') as ben_ana \gset
select tests.login(:'ana');
select is(tests.people(), '- / ben, nobody / Ben Roth', 'Ana sees his request');

-- Accepting. ------------------------------------------------------------------------------------------

select throws_ok(
  format('select tests.write(%L, %L)', 'answer_friend_request', jsonb_build_object('id', :'ben_ana') || payload),
  'PT422', 'invalid_payload', 'refused: ' || what
)
from (values
  ('{}'::jsonb, 'neither yes nor no'),
  ('{"accept": null}', 'null'),
  ('{"accept": "true"}', 'a text'),
  ('{"accept": 1}', 'a number'),
  ('{"accept": true, "name": "Ben"}', 'another key'),
  ('{"accept": true, "id": null}', 'no request'),
  ('{"accept": true, "id": "ben"}', 'a word as the id')
) as bad (payload, what);

select tests.login(:'cleo');
select is(
  tests.answer(:'ben_ana', accept), '{"status": "gone", "rev": null}', 'a stranger cannot answer: ' || accept
)
from unnest(array[true, false]) as accept;
select tests.login(:'ben');
select is(tests.answer(:'ben_ana', true) ->> 'status', 'gone', 'nor can the one who asked');
select is(tests.answer(gen_random_uuid(), true) ->> 'status', 'gone', 'a request that does not exist: the same');

reset role;
update public.profiles set default_currency = case id when :'ben' then 'INR' else 'CHF' end;
select tests.login(:'ana');
-- Ana does not know the address of the Ben who asks her. She could ask many and see what "Accept" does to them.
select tests.ask('ben.roth@example.com');
select tests.outgoing() as asked \gset
select is(
  tests.write('answer_friend_request', jsonb_build_object('id', :'ben_ana', 'accept', true),
    p_op => '0b000000-0000-4000-8000-000000000001', p_seq => 1000),
  '{"status": "ok", "rev": null}', 'Ana accepts'
);
select is(
  api.sync_overview() -> 'friends',
  jsonb_build_array(jsonb_build_object('id', :'ben_ana', 'user_id', :'ben', 'name', 'Ben Roth', 'avatar_path', null,
    'direct_group_id', :'pair')),
  'Ben is her friend, with the hidden group that both sides can compute'
);
select is(
  tests.outgoing(), :'asked'::jsonb,
  'none of her own requests is gone or changed, not even the one to him: nothing tells which address is his'
);
select tests.remove(tests.request(:'ana', 'ben.roth@example.com'));
select is(tests.people(), 'Ben Roth / ben, nobody / -', 'so the one to him stays open');
select results_eq(
  format('select user_id, friend_id, invited_email, status, direct_group_id from public.friendships where id = %L',
    :'ben_ana'),
  format('values (%L::uuid, %L::uuid, null::text, %L, %L::uuid)', :'ben', :'ana', 'accepted', :'pair'),
  'she can read the row now, and the address is gone'
);
select tests.login(:'ben');
select is(tests.people(), 'Ana Silva / - / -', 'Ana is his friend, and he does not see her request any more');
select isnt_empty(
  format('select from public.friendships where id = %L and invited_email is null', :'ben_ana'), 'he can read it too'
);
select tests.login(:'cleo');
select is_empty('select from public.friendships', 'nobody else can');
reset role;
select results_eq(
  format('select status, invited_email, deleted_at from public.friendships where id = %L', :'ana_ben'),
  $$ values ('pending', 'ben@example.com', null::timestamptz) $$, 'the request of Ana is as it was'
);
select is_empty('select from private.declined_friend_requests', 'what was declined is forgotten');

-- The hidden group. -----------------------------------------------------------------------------------

select tests.login(:'ben');
select is(
  api.sync_group(:'pair') #- '{group,created_at}' #- '{group,updated_at}',
  '{
    "group": {
      "id": "4264b7ab-a6df-5ff4-8e14-f2f6648c01db", "name": null, "type": "direct", "default_currency": "INR",
      "simplify_debts": false, "created_by": "a11a0000-0000-4000-8000-000000000001", "rev": 1
    },
    "members": [
      {"id": "a5cd89ab-f0ca-5b33-a489-48bfa9e00b3e", "user_id": "b0b00000-0000-4000-8000-000000000002",
        "name": "Ben Roth", "avatar_path": null, "role": "member", "rev": 1, "deleted_at": null},
      {"id": "e40addaa-5c60-57e0-abab-932e23f12d64", "user_id": "a11a0000-0000-4000-8000-000000000001",
        "name": "Ana Silva", "avatar_path": "ana.jpg", "role": "member", "rev": 1, "deleted_at": null}
    ],
    "expenses": [], "settlements": [], "next_after": 1, "has_more": false
  }',
  'it has no name and no owner, and the currency of the person who asked'
);
select is(
  api.sync_overview() -> 'groups', jsonb_build_array(jsonb_build_object('id', :'pair', 'rev', 1)),
  'it is in the list of groups'
);

-- Repeated, late and crossed answers. -------------------------------------------------------------------

select is(tests.answer(:'ana_ben', true) ->> 'status', 'gone', 'the request of somebody who is a friend by now');
select tests.login(:'ana');
select is(
  tests.write('answer_friend_request', jsonb_build_object('id', :'ben_ana', 'accept', true),
    p_op => '0b000000-0000-4000-8000-000000000001', p_seq => 1000),
  '{"status": "ok", "rev": null}', 'the same request again gets the same answer'
);
select is(tests.answer(:'ben_ana', accept) ->> 'status', 'stale', 'a late one changes nothing: ' || accept)
from unnest(array[true, false]) as accept;
select is(
  tests.write('answer_friend_request', jsonb_build_object('id', :'ben_ana', 'accept', accept), p_seq => 1001),
  '{"status": "gone", "rev": null}', 'a new one finds no open request: ' || accept
)
from unnest(array[true, false]) as accept;
select is(tests.people(), 'Ben Roth / ben, nobody / -', 'they are still friends');
select is(tests.remove(:'ana_ben') ->> 'status', 'ok', 'she can withdraw the request that is left');

-- Asking a friend: nothing may tell whose address it is.
select is(tests.ask('ben@example.com') ->> 'status', 'ok', 'a request to a friend gets the same answer');
select is(tests.people(), 'Ben Roth / ben, nobody / -', 'and stays open too');
select tests.request(:'ana', 'ben@example.com') as again \gset
select tests.login(:'ben');
select is(tests.people(), 'Ana Silva / - / -', 'the friend does not see it');
select is(tests.answer(:'again', true) ->> 'status', 'gone', 'and cannot accept it');

-- The other cases of the currency.
select tests.login(:'cleo');
select tests.ask('dan@example.com'), tests.ask('nobody@example.com');
reset role;
update public.profiles set default_currency = null where id in (:'cleo', :'nora');
select tests.login(:'dan');
select tests.answer(tests.request(:'cleo', 'dan@example.com'), true);
select is(
  (select default_currency::text from public.groups), 'CHF', 'without one, it is the currency of the other person'
);
select tests.login(:'nora');
select tests.answer(tests.request(:'cleo', 'nobody@example.com'), true);
select is((select default_currency::text from public.groups), 'EUR', 'and if both have none, it is the euro');

-- Withdrawing a request. --------------------------------------------------------------------------------

select tests.login(:'ben');
select is(tests.remove(:'again'), '{"status": "gone", "rev": null}', 'only the person who asked can withdraw');
select tests.login(:'dan');
select tests.ask('ben@example.com');
select tests.request(:'dan', 'ben@example.com') as dan_ben \gset
select tests.login(:'ben');
select is(tests.people(), 'Ana Silva / - / Dan', 'Dan asks Ben');
select is(tests.remove(:'dan_ben') ->> 'status', 'gone', 'the person who was asked can only decline');
select is(tests.people(), 'Ana Silva / - / Dan', 'so it is still there');
select tests.login(:'dan');
select throws_ok(
  format('select tests.write(%L, %L)', 'remove_friend', jsonb_build_object('id', :'dan_ben') || payload),
  'PT422', 'invalid_payload', 'refused: ' || what
)
from (values
  ('{"id": null}'::jsonb, 'no friendship'),
  ('{"id": "ben"}', 'a word as the id'),
  ('{"email": "ben@example.com"}', 'another key')
) as bad (payload, what);
select is(
  tests.write('remove_friend', jsonb_build_object('id', :'dan_ben'),
    p_op => '0b000000-0000-4000-8000-000000000002', p_seq => 2000),
  '{"status": "ok", "rev": null}', 'Dan withdraws it'
);
select is(
  tests.write('remove_friend', jsonb_build_object('id', :'dan_ben'),
    p_op => '0b000000-0000-4000-8000-000000000002', p_seq => 2000) ->> 'status',
  'ok', 'the same request again gets the same answer'
);
select is(tests.remove(:'dan_ben') ->> 'status', 'stale', 'a late one is stale');
select is(
  tests.write('remove_friend', jsonb_build_object('id', :'dan_ben'), p_seq => 2001) ->> 'status', 'gone',
  'a new one finds nothing'
);
select is(tests.people(), 'Cleo Marin / - / -', 'the request is gone for him');
select tests.login(:'ben');
select is(tests.people(), 'Ana Silva / - / -', 'and for Ben');
select is(tests.answer(:'dan_ben', true) ->> 'status', 'gone', 'who can no longer accept it');
reset role;
select is_empty(
  $$ select from public.friendships where invited_email is not null and deleted_at is not null $$,
  'no address stays behind'
);

-- Ending a friendship. ----------------------------------------------------------------------------------

create function tests.pay(p_from uuid, p_to uuid) returns jsonb language sql
as $$
  select tests.write('add_settlement', jsonb_build_object('id', gen_random_uuid(),
    'group_id', '4264b7ab-a6df-5ff4-8e14-f2f6648c01db',
    'from_member', extensions.uuid_generate_v5('4264b7ab-a6df-5ff4-8e14-f2f6648c01db', p_from::text),
    'to_member', extensions.uuid_generate_v5('4264b7ab-a6df-5ff4-8e14-f2f6648c01db', p_to::text),
    'amount_minor', 500, 'currency', 'INR', 'method', 'upi', 'settled_on', '2026-12-21'))
$$;
grant execute on function tests.pay(uuid, uuid) to authenticated;

select tests.login(:'cleo');
select is(tests.remove(:'ben_ana') ->> 'status', 'gone', 'a stranger cannot end it');
select tests.login(:'ana');
select tests.write('save_group', '{"id": "60000000-0000-4000-8000-000000000003", "name": "Lisbon Trip",
  "type": "trip", "default_currency": "EUR"}');
select is(
  tests.write('save_group_member', '{"group_id": "60000000-0000-4000-8000-000000000003",
    "id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a", "user_id": "b0b00000-0000-4000-8000-000000000002"}') ->> 'status',
  'ok', 'Ana and Ben also share a normal group'
);
select tests.pay(:'ana', :'ben');
select throws_ok(
  format($$ select tests.write('remove_friend', '{"id": "%s"}', p_seq => 3000) $$, :'ben_ana'),
  'PT409', 'member_has_balance', 'with a balance in the hidden group it cannot end'
);
select is(tests.people(), 'Ben Roth / ben, nobody / -', 'nothing changed');
select tests.pay(:'ben', :'ana');
select tests.login(:'ben');
select is(tests.remove(:'ben_ana'), '{"status": "ok", "rev": null}', 'both can end it, not only who asked');
select is(tests.people(), '- / - / Ana Silva', 'the request that Ana sent as a friend shows up now');
select is(
  api.sync_overview() -> 'groups', '[{"id": "60000000-0000-4000-8000-000000000003", "rev": 2}]',
  'the hidden group is closed, the other one stays'
);
select throws_ok(
  format('select tests.pay(%L, %L)', :'ana', :'ben'), 'PT403', 'not_a_member',
  'a payment that arrives now is refused'
);
select is_empty(format('select from public.friendships where id = %L', :'ben_ana'), 'nobody can read the row any more');
select tests.login(:'ana');
select is(tests.people(), '- / ben, nobody / -', 'she lost her friend');
reset role;
select results_eq(
  format('select rev, deleted_at from public.groups where id = %L', :'pair'), 'values (4::bigint, now())',
  'closing gave the group a new number'
);

-- Friends again: the same group with its history.
select tests.login(:'ben');
select is(tests.answer(:'again', true) ->> 'status', 'ok', 'friends again');
select is(
  (select f ->> 'direct_group_id' from jsonb_array_elements(api.sync_overview() -> 'friends') as f), :'pair',
  'with the same hidden group'
);
select is(
  (select concat_ws(' ', g #>> '{group,rev}', g #>> '{group,default_currency}',
      jsonb_array_length(g -> 'settlements'), jsonb_array_length(g -> 'members'))
    from api.sync_group(:'pair') as g),
  '5 INR 2 2', 'which has a new number, its currency, its payments and its people'
);

-- The daily limit. ------------------------------------------------------------------------------------

reset role;
update private.daily_writes set friend_requests = 19 where user_id = :'dan';
select tests.login(:'dan');
select is(tests.ask('eve@example.com') ->> 'status', 'ok', 'request 20 of a day is fine');
select is(tests.ask('eve@example.com') ->> 'status', 'ok', 'the same address again does not count');
select throws_ok(
  $$ select tests.ask('fay@example.com') $$, 'PT429', 'daily_limit', 'request 21 is refused'
);
select is(tests.people(), 'Cleo Marin / eve / -', 'and not stored');
select tests.remove(tests.request(:'dan', 'eve@example.com'));
select throws_ok(
  $$ select tests.ask('eve@example.com') $$, 'PT429', 'daily_limit', 'withdrawing one gives nothing back'
);

-- Who may do what. --------------------------------------------------------------------------------------

select throws_ok(
  statement, '42501', 'permission denied for table friendships', 'refused: ' || statement
)
from (values
  ($$ insert into public.friendships (user_id, invited_email) values (auth.uid(), 'eve@example.com') $$),
  ('update public.friendships set deleted_at = now()'),
  ('delete from public.friendships')
) as direct (statement);
select throws_ok('select from private.' || object, '42501', null, 'cannot be used alone: ' || object)
from unnest(array['declined_friend_requests', 'confirmed_email(auth.uid())',
  'friendship_of(auth.uid(), auth.uid())', 'requests_to(auth.uid())']) as object;

select tests.login(:'cleo');
select tests.ask('ana@example.com');
select tests.login(:'ana');
select is(tests.people(), 'Ben Roth / nobody / Cleo Marin', 'Ana has a friend and requests in both directions');
reset role;
update public.profiles set status = 'disabled' where id = :'ana';
select tests.login(:'ana');
select is(tests.people(), '- / - / -', 'while her account is disabled she sees nobody');
select is_empty('select from public.friendships', 'not in the table either');
select throws_ok(
  format('select tests.write(%L, %L)', function, '{}'), 'PT403', 'account_disabled', 'nor can it call ' || function
)
from unnest(array['request_friend', 'answer_friend_request', 'remove_friend']) as function;
select tests.login(:'ben');
select is(tests.people(), 'Ana Silva / - / -', 'her friends see no difference');
reset role;
update public.profiles set status = 'active' where id = :'ana';

select tests.login_anon();
select throws_ok(
  format('select tests.write(%L, %L)', function, '{}'), '42501', 'permission denied for schema api',
  'somebody who is not signed in: ' || function
)
from unnest(array['request_friend', 'answer_friend_request', 'remove_friend']) as function;
select throws_ok('select from public.friendships', '42501', null, 'nor can they read the table');

-- A deleted account. ------------------------------------------------------------------------------------

-- Ana asked Ben, and Fay asked Ana. Dan and Cleo asked her too: she declines Dan and has not answered Cleo.
reset role;
update private.daily_writes set friend_requests = 0;
select tests.create_user('fay@example.com', 'Fay') as fay \gset
select tests.login(:'fay');
select tests.ask('ana@example.com');
select tests.login(:'dan');
select tests.ask('ana@example.com');
select tests.login(:'ana');
select tests.answer(tests.request(:'fay', 'ana@example.com'), true);
select tests.answer(tests.request(:'dan', 'ana@example.com'), false);
select tests.ask('cleo@example.com');
select tests.login(:'cleo');
select tests.answer(tests.request(:'ana', 'cleo@example.com'), false);
reset role;
select is((select count(*) from private.declined_friend_requests), 2::bigint, 'Ana declined and was declined');
delete from auth.users where id = :'ana';
select is_empty('select from private.declined_friend_requests', 'both are forgotten when she deletes her account');
select is_empty(
  format('select from public.friendships where %L in (user_id, friend_id)
    and (deleted_at is null or invited_email is not null)', :'ana'),
  'her friendships and requests end, and the addresses in them are erased'
);
select tests.login(:'nora');
select is(tests.people(), 'Cleo Marin / - / -', 'Nora does not see her request any more');
select tests.login(:'fay');
select is(tests.people(), '- / - / -', 'Fay has lost a friend');
select tests.login(:'dan');
select is(tests.people(), 'Cleo Marin / ana / -', 'a request to her address stays open, like one without an account');
select tests.login(:'ben');
select is(tests.people(), '- / - / -', 'so has Ben');
select is(
  (select jsonb_agg(m -> 'name' order by m ->> 'name') from jsonb_array_elements(
    api.sync_group(:'pair') -> 'members') as m), '["Ben Roth", null]',
  'but he keeps the hidden group, with a deleted person'
);
select is(tests.pay(:'ben', :'ana') ->> 'status', 'ok', 'so that they can still settle up');

-- Somebody else gets her address: first Dan, who had asked it himself, then a new account.
reset role;
update auth.users set email = 'ana@example.com' where id = :'dan';
select tests.login(:'dan');
select is(tests.people(), 'Cleo Marin / ana / -', 'nobody gets a request from themselves');
reset role;
update auth.users set email = 'dan@example.com' where id = :'dan';
select tests.create_user('ana@example.com', 'Another Ana') as other_ana \gset
select tests.login(:'other_ana');
select is(tests.people(), '- / - / Cleo Marin, Dan', 'whoever has the address now sees the open requests');

-- The rules of the table, for every later function that writes it. ----------------------------------------

reset role;
select throws_ok(
  format('insert into public.friendships (user_id, %s) values (%L, %s)', columns, :'dan', content), state, null,
  'refused: ' || what
)
from (values
  ('friend_id, status, direct_group_id', format('%L, %L, %L', :'dan', 'accepted', :'pair'), '23514',
    'a friendship with oneself'),
  ('friend_id, status, direct_group_id', format('%L, %L, %L', :'cleo', 'accepted', :'pair'), '23505',
    'a second friendship of two people, in the other order'),
  ('friend_id, status', format('%L, %L', :'ben', 'accepted'), '23514', 'friends without a hidden group'),
  ('status, direct_group_id', format('%L, %L', 'accepted', :'pair'), '23514', 'an accepted request without a friend'),
  ('status', $$ 'pending' $$, '23514', 'an open request without an address'),
  ('invited_email, deleted_at', $$ 'eve@example.com', now() $$, '23514', 'a withdrawn request with an address'),
  ('invited_email', $$ 'Eve@example.com' $$, '23514', 'an address in capitals'),
  ('invited_email', $$ 'ana@example.com' $$, '23505', 'a second open request to one address')
) as bad (columns, content, state, what);

select * from finish();
rollback;
