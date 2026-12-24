-- Profile pictures: the bucket, who may add, read and delete a file in it, avatar_path in save_profile, and who gets
-- it. The same over HTTP, with the real storage service: apps/user_app/test_backend/avatars_test.dart.
begin;
\ir support/helpers.psql
select plan(115);

select tests.create_user('ana@example.com', 'Ana Silva', 'a11a0000-0000-4000-8000-000000000001') as ana \gset
select tests.create_user('ben@example.com', 'Ben Roth', 'b0b00000-0000-4000-8000-000000000002') as ben \gset
select tests.create_user('cleo@example.com', 'Cleo Marin', 'c1e00000-0000-4000-8000-000000000009') as cleo \gset
select tests.create_user('dan@example.com', 'Dan', 'da000000-0000-4000-8000-000000000004') as dan \gset
\set trip 60000000-0000-4000-8000-000000000003
\set pair 4264b7ab-a6df-5ff4-8e14-f2f6648c01db

-- File number n of a person.
create function tests.path(p_user_id uuid, p_number int) returns text language sql
as $$ select format('%s/f0000000-0000-4000-8000-%s.jpg', p_user_id, lpad(p_number::text, 12, '0')) $$;
-- What the storage service does for the signed-in user. It names the request in "storage.operation".
create function tests.upload(
  p_path text, p_operation text default 'storage.object.upload', p_bucket text default 'avatars'
) returns void language plpgsql
as $$
begin
  perform set_config('storage.operation', p_operation, true);
  insert into storage.objects (bucket_id, name) values (p_bucket, p_path);
end
$$;
create function tests.can_open(p_path text, p_operation text default 'storage.object.get_authenticated')
returns boolean language plpgsql
as $$
begin
  perform set_config('storage.operation', p_operation, true);
  return exists (select from storage.objects where bucket_id = 'avatars' and name = p_path);
end
$$;
-- The numbers of the files that the user finds in the folder of a person.
create function tests.list(p_user_id uuid) returns text language plpgsql
as $$
begin
  perform set_config('storage.operation', 'storage.object.list', true);
  return (select string_agg(right(split_part(name, '.', 1), 1), ' ' order by name)
    from storage.search(p_user_id || '/', 'avatars', 100, 2));
end
$$;
create function tests.remove_file(p_path text) returns bigint language plpgsql
as $$
declare
  v_count bigint;
begin
  perform set_config('storage.operation', 'storage.object.delete_many', true);
  perform set_config('storage.allow_delete_query', 'true', true);
  delete from storage.objects where bucket_id = 'avatars' and name = p_path;
  get diagnostics v_count = row_count;
  perform set_config('storage.allow_delete_query', 'false', true);
  return v_count;
end
$$;
create function tests.save_picture(p_path text) returns jsonb language sql
as $$ select tests.write('save_profile', jsonb_build_object('avatar_path', p_path)) $$;
create function tests.request(p_from uuid, p_email text) returns uuid language sql security definer
as $$ select id from public.friendships where user_id = p_from and invited_email = p_email $$;
-- The picture of a person in the group, as the signed-in user gets it.
create function tests.picture_in_group(p_user_id uuid) returns text language sql
as $$
  select m ->> 'avatar_path'
  from jsonb_array_elements(api.sync_group('60000000-0000-4000-8000-000000000003') -> 'members') as m
  where m ->> 'user_id' = p_user_id::text
$$;
create function tests.picture_of(p_list text, p_user_id uuid) returns text language sql
as $$
  select f ->> 'avatar_path' from jsonb_array_elements(api.sync_overview() -> p_list) as f
  where f ->> 'user_id' = p_user_id::text
$$;
grant execute on all functions in schema tests to anon, authenticated;

select tests.path(:'ana', 1) as ana1 \gset
select tests.path(:'ana', 2) as ana2 \gset
select tests.path(:'ana', 3) as ana3 \gset
select tests.path(:'ben', 1) as ben1 \gset

-- The bucket and its policies. ----------------------------------------------------------------------------

select results_eq(
  $$ select id, public, file_size_limit, allowed_mime_types from storage.buckets $$,
  $$ values ('avatars', false, 204800::bigint, array['image/jpeg']) $$,
  'there is one bucket: private, for small JPEG files'
);
select set_eq(
  $$ select format('%s for %s', cmd, roles) from pg_policies where schemaname = 'storage' $$,
  array['INSERT for {authenticated}', 'SELECT for {authenticated}', 'DELETE for {authenticated}'],
  'policies only for adding, reading and deleting, and only for signed-in users'
);

-- Adding. -------------------------------------------------------------------------------------------------

select tests.login(:'ana');
select lives_ok(format('select tests.upload(%L)', :'ana1'), 'a file in the own folder');
select throws_ok(
  format('select tests.upload(%L)', path), '42501', null, 'refused: ' || what
)
from (values
  (:'ben1', 'the folder of somebody else'),
  ('f0000000-0000-4000-8000-000000000009.jpg', 'no folder'),
  (:'ana' || '/me.jpg', 'a name that is not a random id'),
  (:'ana' || '/f0000000-0000-5000-8000-000000000009.jpg', 'an id that is not random'),
  (:'ana' || '/f0000000-0000-4000-8000-000000000009.png', 'another ending'),
  (:'ana' || '/f0000000-0000-4000-8000-000000000009.jpg.jpg', 'two endings'),
  (:'ana' || E'/f0000000-0000-4000-8000-000000000009.jpg\n', 'a line break at the end'),
  (:'ana' || '/F0000000-0000-4000-8000-000000000009.jpg', 'capitals'),
  (:'ana' || '/x/f0000000-0000-4000-8000-000000000009.jpg', 'a folder in the folder'),
  ('/' || tests.path(:'ana', 9), 'a slash at the start'),
  (upper(:'ana') || '/f0000000-0000-4000-8000-000000000009.jpg', 'the own id in capitals')
) as bad (path, what);
select throws_ok(
  format('select tests.upload(%L, %L)', :'ana2', operation), '42501', null,
  'refused, other ways to add a file: ' || operation
)
from unnest(array['storage.object.copy', 'storage.object.move', 'storage.object.sign_upload_url',
  'storage.object.upload_update', 'storage.tus.upload.create', 'storage.s3.upload',
  'storage.s3.upload.create_multipart', 'storage.s3.object.copy', '']) as operation;
select throws_ok(
  format('select tests.upload(%L, p_bucket => %L)', :'ana2', 'other'), '42501', null, 'refused: another bucket'
);
select throws_ok(
  format($$
    insert into storage.objects (bucket_id, name, user_metadata) values ('avatars', %L, '{"a": 1}')
  $$, :'ana2'), '42501', 'metadata_not_allowed', 'refused: other data next to the file'
);
-- The headers that the storage service would send along with the file to everybody who loads it.
select throws_ok(
  format('insert into storage.objects (bucket_id, name, metadata) values (%L, %L, %L)', 'avatars', :'ana2', metadata),
  '42501', 'metadata_not_allowed', 'refused: ' || what
)
from (values
  ('{"mimetype": "image/jpeg", "contentEncoding": "gzip"}', 'a packed file, which can be huge when it is unpacked'),
  ('{"contentEncoding": "br"}', 'another way to pack it'),
  ('{"cacheControl": "public, max-age=31536000"}', 'a file that caches may show to everybody'),
  ('{"cacheControl": "max-age=60, S-MaxAge=31536000"}', 'the same in other words')
) as bad (metadata, what);
select lives_ok(
  format('insert into storage.objects (bucket_id, name, metadata) values (%L, %L, %L)', 'avatars',
    tests.path(:'ana', 6), '{"mimetype": "image/jpeg", "cacheControl": "max-age=3600"}'),
  'what the app sends is fine'
);
select tests.remove_file(tests.path(:'ana', 6));

-- Three files, and the way of the app: add a new one, save it, delete the old one.
select lives_ok(format('select tests.upload(%L)', :'ana2'), 'a second file');
select lives_ok(format('select tests.upload(%L)', :'ana3'), 'a third file');
select throws_ok(
  format('select tests.upload(%L)', tests.path(:'ana', 4)), '42501', 'too_many_pictures', 'refused: a fourth file'
);
reset role;
select throws_ok(
  format('insert into storage.objects (bucket_id, name) values (%L, %L)', 'avatars', tests.path(:'ana', 4)),
  '42501', 'too_many_pictures',
  'also for the storage service itself: it stores with its own rights what a user was allowed to add a moment ago'
);
select throws_ok(
  format('insert into storage.objects (bucket_id, name) values (%L, %L)', 'avatars', 'readme.txt'),
  '42501', 'account_disabled', 'and a file that belongs to nobody'
);
-- Two uploads at the same moment: the second one waits for the first at this lock and then counts its file.
select tests.create_user('eve@example.com', 'Eve') as eve \gset
select is(xmax::text, '0', 'nobody has locked the profile of Eve') from public.profiles where id = :'eve';
select tests.login(:'eve');
select tests.upload(tests.path(:'eve', 1));
reset role;
select isnt(xmax::text, '0', 'an upload locks the own profile') from public.profiles where id = :'eve';

select tests.login(:'ana');
select is(tests.list(:'ana'), '1 2 3', 'she can list her own folder');
select is(tests.remove_file(:'ana3'), 1::bigint, 'and delete a file in it');
select lives_ok(format('select tests.upload(%L)', :'ana3'), 'then there is room again');
select is_empty(
  format('update storage.objects set metadata = %L, name = %L where name = %L returning 1',
    '{}', tests.path(:'ana', 5), :'ana1'),
  'nobody can replace, change or move a file, not even the own one'
);
select is(tests.list(:'ana'), '1 2 3', 'nothing has changed');

-- Every file that is stored counts for the daily limit, so nobody can add and delete without an end.
reset role;
select coalesce(sum(writes), 0) as before from private.daily_writes where user_id = :'ana' \gset
select tests.login(:'ana');
select tests.remove_file(:'ana3');
select tests.upload(:'ana3');
reset role;
select is(writes, :before + 20, 'a file counts as 20 writes') from private.daily_writes where user_id = :'ana';
update private.daily_writes set writes = 1980 where user_id = :'ana';
select tests.login(:'ana');
select tests.remove_file(:'ana3');
select lives_ok(format('select tests.upload(%L)', :'ana3'), 'the last ones of a day');
select tests.remove_file(:'ana3');
select throws_ok(format('select tests.upload(%L)', :'ana3'), '42501', 'daily_limit', 'refused: more than that');
reset role;
update private.daily_writes set writes = 0 where user_id = :'ana';
select tests.login(:'ana');
select tests.upload(:'ana3');

-- avatar_path in save_profile. ------------------------------------------------------------------------------

select tests.write('save_group', jsonb_build_object('id', :'trip', 'name', 'Lisbon Trip', 'type', 'trip',
  'default_currency', 'EUR'));
select throws_ok(
  format('select tests.write(%L, %L)', 'save_profile', jsonb_build_object('avatar_path', path)),
  'PT422', 'invalid_payload', 'refused as the picture: ' || what
)
from (values
  (to_jsonb(:'ben1'::text), 'a file of somebody else'),
  ('"a.jpg"', 'another name'),
  ('""', 'an empty text'),
  (to_jsonb('avatars/' || :'ana1'), 'with the name of the bucket'),
  (to_jsonb(:'ana1' || ' '), 'a space at the end'),
  ('5', 'a number'),
  ('1e131071', 'a number whose text is very long'),
  ('false', 'false'),
  (jsonb_build_array(:'ana1'), 'a list')
) as bad (path, what);
select is(api.sync_group(:'trip') #> '{group,rev}', '1', 'none of this has changed the group');
select is(tests.save_picture(:'ana1') ->> 'status', 'ok', 'a file in the own folder is fine');
select is(api.sync_overview() #>> '{me,avatar_path}', :'ana1', 'sync_overview returns it');
select is(tests.picture_in_group(:'ana'), :'ana1', 'and so does sync_group');
select is(api.sync_group(:'trip') #> '{group,rev}', '2', 'the group has a new number, so the others load it');
select is(api.sync_group(:'trip') #> '{members,0,rev}', '2', 'and so has her row in it');
select tests.write('save_profile', '{"locale": "pt"}');
select tests.save_picture(:'ana1');
select is(api.sync_group(:'trip') #> '{group,rev}', '2', 'the same picture again is no news');
select is(api.sync_overview() #>> '{me,avatar_path}', :'ana1', 'a missing key means unchanged');
reset role;
select writes as before from private.daily_writes where user_id = :'ana' \gset
select tests.login(:'ana');
select is(tests.save_picture(tests.path(:'ana', 7)) ->> 'status', 'ok', 'nobody checks whether the file is there');
reset role;
select is(writes, :before + 2, 'a new picture counts as one more write for each group, like a new name')
from private.daily_writes where user_id = :'ana';
select tests.login(:'ana');
select is(tests.save_picture(null) ->> 'status', 'ok', 'null removes the picture');
select is(tests.picture_in_group(:'ana'), null, 'for the others too');
select is(api.sync_group(:'trip') #> '{group,rev}', '4', 'with a new number again');

-- Reading. --------------------------------------------------------------------------------------------------
-- Ana has the files 1, 2 and 3. Number 1 is her picture.

select tests.save_picture(:'ana1');
select ok(tests.can_open(:'ana2'), 'Ana opens every file of her own');
-- A link stays open for as long as she wants, also after her account was disabled or deleted.
select ok(not tests.can_open(:'ana1', operation), 'but she gets no link to it, and no copy: ' || operation)
from unnest(array['storage.object.sign', 'storage.object.sign_many', 'storage.object.copy', 'storage.s3.object.get',
  'storage.render.image_sign', '']) as operation;
select tests.login(:'ben');
select tests.upload(:'ben1');
select tests.save_picture(:'ben1');
select ok(not tests.can_open(:'ana1'), 'a stranger does not');
select is(tests.list(:'ana'), null, 'nor lists her folder');
select is(tests.remove_file(:'ana1'), 0::bigint, 'nor deletes it');
select tests.login_anon();
select ok(not tests.can_open(:'ana1'), 'somebody who is not signed in sees no file');
select throws_ok(format('select tests.upload(%L)', tests.path(:'ana', 8)), '42501', null, 'and adds none');

-- A request shows the picture of the person who asked, never that of the other one.
select tests.login(:'ana');
select tests.write('request_friend', '{"email": "ben@example.com"}');
select ok(not tests.can_open(:'ben1'), 'asking somebody shows nothing');
select tests.login(:'ben');
select is(tests.picture_of('incoming_requests', :'ana'), :'ana1', 'Ben gets her picture with the request');
select ok(tests.can_open(:'ana1'), 'and can open it');
select ok(not tests.can_open(:'ana2'), 'but not her other files');
reset role;
update public.profiles set status = 'disabled' where id = :'ben';
select tests.login(:'ben');
select ok(not tests.can_open(:'ana1'), 'nor any file while his own account is disabled');
reset role;
update public.profiles set status = 'active' where id = :'ben';
select tests.login(:'ben');
select tests.write('answer_friend_request',
  jsonb_build_object('id', tests.request(:'ana', 'ben@example.com'), 'accept', false));
select ok(not tests.can_open(:'ana1'), 'not any more after "Decline"');
select tests.login(:'ana');
select ok(not tests.can_open(:'ben1'), 'and she still sees nothing of him');

-- Friends.
select tests.login(:'ben');
select tests.write('answer_friend_request',
  jsonb_build_object('id', tests.request(:'ana', 'ben@example.com'), 'accept', true));
select is(tests.picture_of('friends', :'ana'), :'ana1', 'a friend gets the picture');
select ok(tests.can_open(:'ana1'), 'and can open it');
select ok(not tests.can_open(:'ana2'), 'only this one');
select ok(not tests.can_open(:'ana1', operation), 'but not in another way: ' || operation)
from unnest(array['storage.object.sign', 'storage.object.sign_many', 'storage.object.copy', 'storage.object.list',
  'storage.object.list_v2', 'storage.s3.object.get', 'storage.s3.object.list', 'storage.render.image_authenticated',
  '']) as operation;
select is(tests.list(:'ana'), null, 'her folder looks empty');
select is(tests.remove_file(:'ana1'), 0::bigint, 'and he cannot delete her picture');
select tests.login(:'ana');
select tests.save_picture(:'ana2');
select tests.login(:'ben');
select is(tests.can_open(:'ana1') || ' ' || tests.can_open(:'ana2'), 'false true', 'only the picture she has now');

-- People in a group, without a friendship: Cleo is a member, Dan has left.
reset role;
select tests.add_member(:'trip', :'cleo'), tests.add_member(:'trip', :'dan');
select tests.login(:'dan');
select tests.upload(tests.path(:'dan', 1));
select tests.save_picture(tests.path(:'dan', 1));
select ok(tests.can_open(:'ana2'), 'a member of the same group opens it');
select tests.write('remove_group_member',
  jsonb_build_object('group_id', :'trip', 'id', extensions.uuid_generate_v5(:'trip', :'dan')));
select ok(not tests.can_open(:'ana2'), 'a former member does not');
select tests.login(:'cleo');
select is(tests.picture_in_group(:'dan'), null, 'the group does not get the picture of somebody who left');
select ok(not tests.can_open(tests.path(:'dan', 1)), 'nor the file');

-- Accounts that are disabled or deleted. ----------------------------------------------------------------------

reset role;
update public.profiles set status = 'disabled' where id = :'ana';
select tests.login(:'cleo');
select is(tests.picture_in_group(:'ana'), null, 'the group does not see the picture of a disabled account');
select tests.login(:'ben');
select is(tests.picture_of('friends', :'ana'), null, 'nor do friends');
select ok(not tests.can_open(:'ana2'), 'nor can they open the file');
select tests.login(:'ana');
select is(
  concat_ws(' ', tests.can_open(:'ana2'), tests.can_open(:'ben1'), tests.list(:'ana'), tests.remove_file(:'ana3')),
  'f f 0', 'a disabled account opens, lists and deletes nothing'
);
select throws_ok(format('select tests.upload(%L)', tests.path(:'ana', 8)), '42501', null, 'and adds nothing');
reset role;
select throws_ok(
  format('insert into storage.objects (bucket_id, name) values (%L, %L)', 'avatars', tests.path(:'ana', 8)),
  '42501', 'account_disabled', 'also when the upload had begun before'
);
update public.profiles set status = 'active' where id = :'ana';
select tests.login(:'ben');
select is(tests.picture_of('friends', :'ana'), :'ana2', 'the picture is back when the account is');

reset role;
delete from auth.users where id = :'ana';
select tests.login(:'cleo');
select is(tests.picture_in_group(:'ana'), null, 'a deleted account has no picture');
select ok(not tests.can_open(:'ana2'), 'and its files are closed for everybody');
reset role;
-- The rule of docs/SYNC_CONTRACT.md, section 5. The files themselves can only be deleted through the storage service.
select results_eq(
  $$
    select name from storage.objects
    where bucket_id = 'avatars'
      and private.avatar_owner(name) in (select id from public.profiles where status = 'deleted')
    order by name
  $$,
  array[:'ana1', :'ana2', :'ana3'], 'this is how the files of deleted accounts are found'
);

select * from finish();
rollback;
