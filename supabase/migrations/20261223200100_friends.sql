-- Friend requests by email address, the hidden group of two friends, and friends as members of a group. The keys,
-- the order of the checks and their errors: docs/SYNC_CONTRACT.md, section 3.
--
-- The main rule: nobody may find out whether an address has an account. So asking never looks it up, and declining
-- leaves no trace for the person who asked. Only "Accept" tells them whose address it is.

-- Tables. ---------------------------------------------------------------------------------------------

create table public.friendships (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id), -- who asked
  friend_id uuid references public.profiles (id),
  -- Only while the request is open. Afterwards nobody needs the address any more.
  invited_email text check (
    invited_email = lower(invited_email) and char_length(invited_email) <= 254
    and invited_email ~ '^[^\s@]+@[^\s@]+$'
  ),
  status text not null default 'pending' check (status in ('pending', 'accepted')),
  direct_group_id uuid references public.groups (id), -- the hidden group for their shared expenses
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz, -- withdrawn, or no longer friends
  check (friend_id <> user_id),
  check ((status = 'accepted') = (friend_id is not null)),
  check ((status = 'accepted') = (direct_group_id is not null)),
  check ((status = 'pending' and deleted_at is null) = (invited_email is not null))
);
create unique index friendships_one_request on public.friendships (user_id, invited_email)
  where deleted_at is null;
-- "friend_id is not null", because least and greatest skip a null: without it, one open request per person.
create unique index friendships_one_per_pair
  on public.friendships (least(user_id, friend_id), greatest(user_id, friend_id))
  where friend_id is not null and deleted_at is null;
create index on public.friendships (friend_id);
create index on public.friendships (invited_email);
alter table public.friendships enable row level security;

-- An open request is only for the person who asked: friend_id is null until somebody accepts. The status of the
-- account counts as it does for groups.
create policy "my friendships" on public.friendships for select to authenticated
  using (
    deleted_at is null
    and (select id from public.profiles where id = (select auth.uid()) and status = 'active')
      in (user_id, friend_id)
  );
grant select on public.friendships to authenticated;

-- Who declined whom. Not a column in friendships, because the person who asked can read that row.
create table private.declined_friend_requests (
  user_id uuid not null, -- who asked
  declined_by uuid not null,
  primary key (user_id, declined_by)
);
create index on private.declined_friend_requests (declined_by);
alter table private.declined_friend_requests enable row level security;

alter table private.daily_writes
  add column friend_requests int not null default 0,
  add column people_added int not null default 0; -- friends who were added to a group

-- What the functions share. ---------------------------------------------------------------------------

-- An address counts only when it is confirmed. Otherwise somebody could sign up with the address of another
-- person and read who asked them.
create function private.confirmed_email(p_user_id uuid) returns text
language sql stable set search_path = ''
as $$ select lower(email) from auth.users where id = p_user_id and email_confirmed_at is not null $$;

-- The id of the friendship of two people, in either order. Null when they are not friends.
create function private.friendship_of(p_one uuid, p_other uuid) returns uuid
language sql stable set search_path = ''
as $$
  select id from public.friendships
  where least(user_id, friend_id) = least(p_one, p_other)
    and greatest(user_id, friend_id) = greatest(p_one, p_other)
    and friend_id is not null and deleted_at is null
$$;

-- The hidden group of two people always has the same id, so there can only be one.
create function private.direct_group_id(p_one uuid, p_other uuid) returns uuid
language sql immutable set search_path = ''
as $$ select extensions.uuid_generate_v5(least(p_one, p_other), greatest(p_one, p_other)::text) $$;

-- The open requests that this person may answer, with those they declined earlier.
create function private.requests_to(p_user_id uuid)
returns table (id uuid, user_id uuid, created_at timestamptz, declined boolean)
language sql stable set search_path = ''
as $$
  select f.id, f.user_id, f.created_at, exists (
    select from private.declined_friend_requests d where d.user_id = f.user_id and d.declined_by = p_user_id
  )
  from public.friendships f
  join public.profiles p on p.id = f.user_id and p.status = 'active'
  where f.invited_email = private.confirmed_email(p_user_id)
    and f.user_id <> p_user_id
    and private.friendship_of(f.user_id, p_user_id) is null
$$;

-- request_friend. -------------------------------------------------------------------------------------

create function private.request_friend(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_answer jsonb := private.begin_write(p_op_id, p_device_id, p_device_seq, p);
  v_email text;
  v_requests int;
begin
  if v_answer is not null then
    return v_answer;
  end if;
  if p - 'email' <> '{}' or jsonb_typeof(p -> 'email') is distinct from 'string' then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;
  v_email := lower(btrim(p ->> 'email'));
  if char_length(v_email) > 254 or v_email !~ '^[^\s@]+@[^\s@]+$' or v_email = private.confirmed_email(v_user) then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;

  -- Never look here whether the address has an account, or whether it is that of a friend: the answer, the list of
  -- open requests and the time this takes have to be the same.
  insert into public.friendships (user_id, invited_email) values (v_user, v_email)
  on conflict (user_id, invited_email) where deleted_at is null do nothing;
  if found then
    update private.daily_writes set friend_requests = friend_requests + 1
    where user_id = v_user and day = (now() at time zone 'utc')::date
    returning friend_requests into strict v_requests;
    if v_requests > 20 then
      raise sqlstate 'PT429' using message = 'daily_limit';
    end if;
  end if;
  return private.finish_write(p_op_id, 'ok');
end
$$;

create function api.request_friend(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language sql security invoker set search_path = ''
as $$ select private.request_friend(p_op_id, p_device_id, p_device_seq, p) $$;

grant execute on function
  api.request_friend(uuid, uuid, bigint, jsonb), private.request_friend(uuid, uuid, bigint, jsonb)
  to authenticated;

-- answer_friend_request. ------------------------------------------------------------------------------

create function private.answer_friend_request(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_answer jsonb := private.begin_write(p_op_id, p_device_id, p_device_seq, p);
  v_id uuid;
  v_accept boolean := coalesce(p -> 'accept' = 'true', false);
  v_asker uuid;
  v_group_id uuid;
begin
  if v_answer is not null then
    return v_answer;
  end if;
  if not private.json_is_uuid(p -> 'id') then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;
  v_id := (p ->> 'id')::uuid;
  select user_id into v_asker from public.friendships where id = v_id;
  v_group_id := private.direct_group_id(v_user, v_asker);

  -- "Decline" takes no lock: a lock leaves a mark in the row (xmax), and the person who asked has the right to read it.
  if v_accept then
    -- First the pair. When two people accept each other at the same moment, the second one waits here, finds that they
    -- are friends by now, and gets "gone".
    perform pg_advisory_xact_lock(hashtextextended(v_group_id::text, 0));
    perform from public.friendships where id = v_id for no key update;
  end if;
  if not private.accept_counter(p_device_id, v_id, p_device_seq) then
    return private.finish_write(p_op_id, 'stale');
  end if;

  if p - array['id', 'accept'] <> '{}' or jsonb_typeof(p -> 'accept') is distinct from 'boolean' then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;
  if not exists (select from private.requests_to(v_user) where id = v_id) then
    return private.finish_write(p_op_id, 'gone');
  end if;

  if not v_accept then
    insert into private.declined_friend_requests (user_id, declined_by) values (v_asker, v_user)
    on conflict do nothing;
    return private.finish_write(p_op_id, 'ok');
  end if;

  -- The hidden group: open again with all its old content, or a new one.
  update public.groups set deleted_at = null, rev = rev + 1 where id = v_group_id;
  if not found then
    insert into public.groups (id, type, default_currency, created_by)
    values (v_group_id, 'direct', coalesce(
      (select default_currency from public.profiles where id = v_asker),
      (select default_currency from public.profiles where id = v_user),
      'EUR'
    ), v_user);
    insert into public.group_members (id, group_id, user_id, rev)
    select private.member_id(v_group_id, person), v_group_id, person, 1
    from unnest(array[v_asker, v_user]) as person;
  end if;

  update public.friendships
  set friend_id = v_user, invited_email = null, status = 'accepted', direct_group_id = v_group_id,
    updated_at = now()
  where id = v_id;
  -- An own request to them stays open. If it disappeared, somebody who asked many addresses before would now know
  -- which one belongs to this person.
  delete from private.declined_friend_requests
  where (user_id, declined_by) in ((v_asker, v_user), (v_user, v_asker));
  return private.finish_write(p_op_id, 'ok');
end
$$;

create function api.answer_friend_request(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language sql security invoker set search_path = ''
as $$ select private.answer_friend_request(p_op_id, p_device_id, p_device_seq, p) $$;

grant execute on function
  api.answer_friend_request(uuid, uuid, bigint, jsonb), private.answer_friend_request(uuid, uuid, bigint, jsonb)
  to authenticated;

-- remove_friend: withdraws a request, or ends a friendship. -------------------------------------------

create function private.remove_friend(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_answer jsonb := private.begin_write(p_op_id, p_device_id, p_device_seq, p);
  v_id uuid;
  v_friendship public.friendships;
begin
  if v_answer is not null then
    return v_answer;
  end if;
  if not private.json_is_uuid(p -> 'id') then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;
  v_id := (p ->> 'id')::uuid;

  -- Only one the caller may remove. For everybody else there is nothing here, and no lock either.
  select * into v_friendship from public.friendships
  where id = v_id and deleted_at is null and v_user in (user_id, friend_id)
  for no key update;
  if not private.accept_counter(p_device_id, v_id, p_device_seq) then
    return private.finish_write(p_op_id, 'stale');
  end if;
  if p - 'id' <> '{}' then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;
  if v_friendship.id is null then
    return private.finish_write(p_op_id, 'gone');
  end if;

  if v_friendship.status = 'accepted' then
    -- The lock keeps new expenses and payments out until the group is closed.
    perform from public.groups where id = v_friendship.direct_group_id for no key update;
    if exists (select from private.group_nets(v_friendship.direct_group_id) where net_minor <> 0) then
      raise sqlstate 'PT409' using message = 'member_has_balance';
    end if;
    update public.groups set deleted_at = now(), rev = rev + 1 where id = v_friendship.direct_group_id;
  end if;
  update public.friendships set invited_email = null, deleted_at = now(), updated_at = now() where id = v_id;
  return private.finish_write(p_op_id, 'ok');
end
$$;

create function api.remove_friend(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language sql security invoker set search_path = ''
as $$ select private.remove_friend(p_op_id, p_device_id, p_device_seq, p) $$;

grant execute on function
  api.remove_friend(uuid, uuid, bigint, jsonb), private.remove_friend(uuid, uuid, bigint, jsonb)
  to authenticated;

-- save_group_member: now also for friends. ------------------------------------------------------------

create or replace function private.save_group_member(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_answer jsonb := private.begin_write(p_op_id, p_device_id, p_device_seq, p);
  v_id uuid;
  v_person uuid; -- null for a placeholder
  v_is_friend boolean;
  v_group public.groups;
  v_member public.group_members;
  v_rev bigint;
  v_people_added int;
begin
  if v_answer is not null then
    return v_answer;
  end if;
  if not (private.json_is_uuid(p -> 'group_id') and private.json_is_uuid(p -> 'id')) then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;
  v_id := (p ->> 'id')::uuid;

  -- Before the group, because locks have one order. The friendship then stays until this is done: a friend who is
  -- just deleting the account is either no friend any more, or the deletion waits and finds them in this group.
  if private.json_is_uuid(p -> 'user_id') then
    v_person := (p ->> 'user_id')::uuid;
    perform from public.friendships
    where id = private.friendship_of(auth.uid(), v_person) and deleted_at is null
    for share;
    v_is_friend := found;
  end if;

  v_group := private.lock_group((p ->> 'group_id')::uuid);
  select * into v_member from public.group_members where id = v_id and group_id = v_group.id;
  if not private.accept_counter(p_device_id, v_id, p_device_seq) then
    return private.finish_write(p_op_id, 'stale', v_member.rev);
  end if;

  if exists (
      select from jsonb_each(p)
      where not case key
        when 'id' then true
        when 'group_id' then true
        when 'user_id' then v_id = private.member_id(v_group.id, v_person)
        -- The id of a placeholder is random, so it can never be the id of a person with an account.
        when 'placeholder_name' then
          private.json_is_line(value, 50) and uuid_extract_version(v_id) is not distinct from 4
        else false
      end
    )
    or (p ? 'user_id') = (p ? 'placeholder_name')
    -- Null as the account, or not an id.
    or (p ? 'user_id') <> (v_person is not null)
    or v_group.type = 'direct'
  then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;

  if v_person is not null then
    -- In the group already: nothing to do, whoever added them.
    if v_member.id is not null and v_member.deleted_at is null then
      return private.finish_write(p_op_id, 'ok', v_member.rev);
    end if;
    if not v_is_friend then
      raise sqlstate 'PT403' using message = 'not_a_friend';
    end if;
  end if;

  v_rev := private.next_rev(v_group.id);
  if v_member.id is not null then
    update public.group_members
    set placeholder_name = btrim(p ->> 'placeholder_name'),
      left_name = null,
      joined_at = case when deleted_at is null then joined_at else now() end,
      deleted_at = null,
      rev = v_rev,
      updated_at = now()
    where id = v_id;
  else
    insert into public.group_members (id, group_id, user_id, placeholder_name, rev)
    values (v_id, v_group.id, v_person, btrim(p ->> 'placeholder_name'), v_rev)
    on conflict do nothing;
    -- The id belongs to a member of another group.
    if not found then
      raise sqlstate 'PT422' using message = 'invalid_payload';
    end if;
  end if;
  -- People who left count for the second limit: they stay in the list that comes with every page.
  if (
    select count(*) filter (where deleted_at is null) > 100 or count(*) > 500
    from public.group_members where group_id = v_group.id
  ) then
    raise sqlstate 'PT409' using message = 'group_full';
  end if;

  -- Nobody is asked before a friend adds them, so there are two limits. 400 is less than the 500 of save_group: others
  -- can never use up all places of a person. Two friends at the same moment can go over it by one, which does no harm.
  if v_person is not null then
    if private.group_count(v_person) > 400 then
      raise sqlstate 'PT409' using message = 'too_many_groups';
    end if;
    update private.daily_writes set people_added = people_added + 1
    where user_id = auth.uid() and day = (now() at time zone 'utc')::date
    returning people_added into strict v_people_added;
    if v_people_added > 100 then
      raise sqlstate 'PT429' using message = 'daily_limit';
    end if;
  end if;
  return private.finish_write(p_op_id, 'ok', v_rev);
end
$$;

-- A new name: now it also waits for friends. ------------------------------------------------------------

create or replace function private.announce_profile() returns void
language plpgsql set search_path = ''
as $$
declare
  v_group_ids uuid[];
  v_group_id uuid;
  v_rev bigint;
begin
  -- A friend may be adding the caller to a group at this moment, or accept their request. Both lock the friendship.
  -- So either they come first, and the new group is in the list below, or they wait and get the new name.
  perform from public.friendships
  where auth.uid() in (user_id, friend_id) and deleted_at is null
  order by id for no key update;

  v_group_ids := array(select id from private.my_group_ids() as id order by id);
  perform private.count_extra_writes(least(cardinality(v_group_ids), 200));
  foreach v_group_id in array v_group_ids loop
    v_rev := private.next_rev(v_group_id);
    update public.group_members set rev = v_rev
    where group_id = v_group_id and user_id = auth.uid() and deleted_at is null;
  end loop;
end
$$;

-- A deleted account: now it also ends the friendships. ------------------------------------------------

create or replace function private.handle_deleted_user() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  v_group_id uuid;
  v_rev bigint;
  v_was_owner boolean;
begin
  -- First the profile: this waits for a write of the same person that is still running (begin_write).
  update public.profiles
  set status = 'deleted', display_name = null, avatar_path = null, default_currency = null,
    locale = null, last_seen_at = null, updated_at = now()
  where id = old.id;
  delete from private.client_ops where user_id = old.id;
  delete from private.device_counters where user_id = old.id;
  delete from private.daily_writes where user_id = old.id;

  -- Locked in one order first, so that two friends can delete their accounts at the same moment. Requests that
  -- others sent to this address stay open, as for every address without an account.
  perform from public.friendships
  where old.id in (user_id, friend_id) and deleted_at is null
  order by id for no key update;
  update public.friendships set invited_email = null, deleted_at = now(), updated_at = now()
  where old.id in (user_id, friend_id) and deleted_at is null;
  delete from private.declined_friend_requests where old.id in (user_id, declined_by);

  -- They stay a member, as "Deleted user", so that the others can still settle up. The new numbers bring this
  -- to the devices.
  for v_group_id in
    select group_id from public.group_members where user_id = old.id order by group_id
  loop
    v_rev := private.next_rev(v_group_id);
    -- Only now, under the lock: a moment ago somebody else may have passed the group on to them.
    select role = 'owner' into strict v_was_owner
    from public.group_members where group_id = v_group_id and user_id = old.id;
    update public.group_members set role = 'member', left_name = null, rev = v_rev, updated_at = now()
    where group_id = v_group_id and user_id = old.id;
    if v_was_owner then
      perform private.pass_on_group(v_group_id, v_rev);
    end if;
  end loop;
  return null;
end
$$;

-- Reading. --------------------------------------------------------------------------------------------

-- The friends of the caller with their names and pictures.
create function private.my_friends() returns jsonb
language sql stable security definer set search_path = ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'user_id', friend.id, 'name', friend.display_name,
    'avatar_path', friend.avatar_path, 'direct_group_id', f.direct_group_id)), '[]')
  from public.profiles me
  join public.friendships f on me.id in (f.user_id, f.friend_id) and f.status = 'accepted' and f.deleted_at is null
  join public.profiles friend on friend.id = case f.user_id when me.id then f.friend_id else f.user_id end
  where me.id = auth.uid() and me.status = 'active'
$$;

-- The requests to the caller, with the names of the people who asked.
create function private.my_friend_requests() returns jsonb
language sql stable security definer set search_path = ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'user_id', asker.id, 'name', asker.display_name,
    'avatar_path', asker.avatar_path, 'created_at', r.created_at)), '[]')
  from public.profiles me
  cross join lateral private.requests_to(me.id) as r
  join public.profiles asker on asker.id = r.user_id
  where me.id = auth.uid() and me.status = 'active' and not r.declined
$$;

grant execute on function private.my_friends(), private.my_friend_requests() to authenticated;

-- The policies let through only the own groups and the own open requests, and nothing for an account that is not
-- active.
create or replace function api.sync_overview() returns jsonb
language sql stable security invoker set search_path = ''
as $$
  select jsonb_build_object(
    'epoch', private.sync_epoch(),
    'me', (
      select jsonb_build_object('id', id, 'display_name', display_name, 'avatar_path', avatar_path,
        'default_currency', default_currency, 'locale', locale, 'status', status)
      from public.profiles where id = (select auth.uid())
    ),
    'groups', (
      select coalesce(jsonb_agg(jsonb_build_object('id', id, 'rev', rev)), '[]') from public.groups
    ),
    'friends', private.my_friends(),
    'outgoing_requests', (
      select coalesce(jsonb_agg(jsonb_build_object('id', id, 'email', invited_email, 'created_at', created_at)), '[]')
      from public.friendships where status = 'pending'
    ),
    'incoming_requests', private.my_friend_requests()
  )
$$;
