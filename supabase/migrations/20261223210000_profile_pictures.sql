-- Profile pictures: a private bucket, who may add, read and delete a file in it, and avatar_path in save_profile and
-- in the answers. Exact rules: docs/SYNC_CONTRACT.md, section 5.

-- Made here and not in config.jsonc, which never reaches a hosted project. A bucket that somebody has made by hand
-- gets the right settings.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', false, 204800, '{image/jpeg}')
on conflict (id) do update
  set public = excluded.public, file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

-- Whose file this is. Null when the path has not exactly the form <user id>/<random id>.jpg.
create function private.avatar_owner(p_path text) returns uuid
language sql immutable set search_path = ''
as $$
  select substring(p_path from '^([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})'
    '/[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\.jpg$')::uuid
$$;

-- Whether this file is the picture that somebody has now, and the caller gets the picture of this person from
-- sync_group or sync_overview: in the same group, or with a request that waits for an answer. Friends are always
-- together in their hidden group.
create function private.sees_avatar(p_path text) returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select from public.profiles me
    join public.profiles p on p.id = private.avatar_owner(p_path)
    where me.id = auth.uid() and me.status = 'active' and p.avatar_path = p_path and p.status = 'active'
      and (
        exists (
          select from public.group_members m
          where m.user_id = p.id and m.deleted_at is null and m.group_id in (select private.my_group_ids())
        )
        or exists (select from private.requests_to(me.id) as r where r.user_id = p.id and not r.declined)
      )
  )
$$;
grant execute on function private.avatar_owner(text), private.sees_avatar(text) to authenticated;

-- The storage service names the kind of request, and the policies let through only what the app does. So nobody can
-- make a link, not even to the own picture: the service never asks again whether it may still be opened, and it would
-- work for years after the account was disabled or deleted.
-- There is no policy for update: nobody can replace or move a file.
create policy "add a picture" on storage.objects for insert to authenticated
  with check (
    bucket_id = 'avatars' and storage.allow_only_operation('storage.object.upload')
    and private.avatar_owner(name)
      = (select id from public.profiles where id = (select auth.uid()) and status = 'active')
  );
create policy "see own pictures and those of people I know" on storage.objects for select to authenticated
  using (
    bucket_id = 'avatars' and (
      (
        storage.allow_any_operation(array['storage.object.upload', 'storage.object.get_authenticated',
          'storage.object.list', 'storage.object.delete_many'])
        and private.avatar_owner(name)
          = (select id from public.profiles where id = (select auth.uid()) and status = 'active')
      )
      or (storage.allow_only_operation('storage.object.get_authenticated') and private.sees_avatar(name))
    )
  );
create policy "delete own pictures" on storage.objects for delete to authenticated
  using (
    bucket_id = 'avatars'
    and private.avatar_owner(name)
      = (select id from public.profiles where id = (select auth.uid()) and status = 'active')
  );

-- At most three files per person. A policy cannot count them: the service first asks whether somebody may upload, and
-- stores the row later with its own rights. So several uploads at the same moment would all pass. The lock puts them
-- in a row, and no file arrives after the account was deleted. The error code makes it a 403 for the app.
-- The service also runs this when it only asks, and then undoes it. So a file counts once for the daily limit.
create function private.check_avatar() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  v_owner uuid := private.avatar_owner(new.name);
  v_writes int;
begin
  perform from public.profiles where id = v_owner and status = 'active' for no key update;
  if not found then
    raise insufficient_privilege using message = 'account_disabled';
  end if;
  if (
    -- Everything between "<id>/" and "<id>0", the next character: this way the index of the table works.
    select count(*) from storage.objects
    where bucket_id = 'avatars' and name collate "C" > v_owner || '/' and name collate "C" < v_owner || '0'
  ) > 3 then
    raise insufficient_privilege using message = 'too_many_pictures';
  end if;
  -- The service sends these along to everybody who loads the file. A packed file could be a thousand times as large
  -- when the app of somebody else unpacks it, and a public one could stay in a cache between the two that asks nobody.
  -- The app sends neither, and no data of its own.
  if new.user_metadata <> '{}' or new.metadata ? 'contentEncoding'
    or new.metadata ->> 'cacheControl' ~* 'public|s-maxage|must-revalidate'
  then
    raise insufficient_privilege using message = 'metadata_not_allowed';
  end if;
  -- A file is as much work as 20 writes. Without this, adding and deleting would have no end.
  insert into private.daily_writes as d (user_id, day, writes)
  values (v_owner, (now() at time zone 'utc')::date, 20)
  on conflict (user_id, day) do update set writes = d.writes + excluded.writes
  returning writes into v_writes;
  if v_writes > 2000 then
    raise insufficient_privilege using message = 'daily_limit';
  end if;
  return null;
end
$$;
create trigger check_avatar after insert on storage.objects
  for each row when (new.bucket_id = 'avatars') execute function private.check_avatar();

-- save_profile: now with the picture. ------------------------------------------------------------------

create or replace function private.save_profile(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_answer jsonb := private.begin_write(p_op_id, p_device_id, p_device_seq, p);
  v_old public.profiles;
  v_new public.profiles;
begin
  if v_answer is not null then
    return v_answer;
  end if;
  if not private.accept_counter(p_device_id, v_user, p_device_seq) then
    return private.finish_write(p_op_id, 'stale');
  end if;

  -- Only these keys, each with the right type. The language may be cleared: the app then follows the device. So may
  -- the picture. Whether its file exists does not matter: without one the app shows the initials.
  if exists (
    select from jsonb_each(p)
    where not case key
      when 'display_name' then private.json_is_line(value, 50)
      when 'default_currency' then private.json_is_currency(value)
      when 'locale' then jsonb_typeof(value) in ('string', 'null')
      when 'avatar_path' then value = 'null'
        or coalesce(jsonb_typeof(value) = 'string' and private.avatar_owner(value #>> '{}') = v_user, false)
      else false
    end
  ) then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;

  select * into v_old from public.profiles where id = v_user;
  begin
    update public.profiles
    set display_name = coalesce(btrim(p ->> 'display_name'), display_name),
      avatar_path = case when p ? 'avatar_path' then p ->> 'avatar_path' else avatar_path end,
      default_currency = coalesce(p ->> 'default_currency', default_currency),
      locale = case when p ? 'locale' then p ->> 'locale' else locale end,
      updated_at = now()
    where id = v_user
    returning * into v_new;
  exception
    -- The check of the table knows the form of a language. Its own message would show the whole row.
    when check_violation then
      raise sqlstate 'PT422' using message = 'invalid_payload';
  end;

  if (v_new.display_name, v_new.avatar_path) is distinct from (v_old.display_name, v_old.avatar_path) then
    perform private.announce_profile();
  end if;
  return private.finish_write(p_op_id, 'ok');
end
$$;

-- Reading: nobody gets the picture of a disabled account. A deleted one has none. ------------------------

create or replace function private.members_with_names(p_group_id uuid) returns jsonb
language sql stable security definer set search_path = ''
as $$
  select jsonb_agg(
    jsonb_build_object(
      'id', m.id,
      'user_id', m.user_id,
      'name', case
        when m.user_id is null then m.placeholder_name
        when m.deleted_at is not null then m.left_name
        else p.display_name
      end,
      'avatar_path', case when m.deleted_at is null and p.status = 'active' then p.avatar_path end,
      'role', m.role,
      'rev', m.rev,
      'deleted_at', m.deleted_at
    ) order by m.id
  )
  from public.group_members m
  left join public.profiles p on p.id = m.user_id
  where private.is_group_member(p_group_id) and m.group_id = p_group_id
$$;

create or replace function private.my_friends() returns jsonb
language sql stable security definer set search_path = ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'user_id', friend.id, 'name', friend.display_name,
    'avatar_path', case friend.status when 'active' then friend.avatar_path end,
    'direct_group_id', f.direct_group_id)), '[]')
  from public.profiles me
  join public.friendships f on me.id in (f.user_id, f.friend_id) and f.status = 'accepted' and f.deleted_at is null
  join public.profiles friend on friend.id = case f.user_id when me.id then f.friend_id else f.user_id end
  where me.id = auth.uid() and me.status = 'active'
$$;
