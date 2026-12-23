-- Groups and their members. What the functions accept and answer: docs/SYNC_CONTRACT.md.

-- The form of texts and payloads. ---------------------------------------------------------------------

-- One line of text without spaces around it: no control characters, and none that turn the direction of the
-- text after it, for example of an amount. The same rule as for the name in a profile.
create function private.is_line(p_text text, p_max int) returns boolean
language sql immutable set search_path = ''
as $$
  select char_length(p_text) between 1 and p_max
    and p_text !~ '^\s|\s$|[[:cntrl:]\u2028-\u202E\u2066-\u2069]'
$$;

-- For one value of a payload. They answer false, never null, also for a key that is missing.

create function private.json_is_line(p jsonb, p_max int) returns boolean
language sql immutable set search_path = ''
as $$
  select coalesce(jsonb_typeof(p) = 'string' and private.is_line(btrim(p #>> '{}'), p_max), false)
$$;

-- Only the form the apps send. Postgres itself would also take capitals, brackets and missing hyphens.
create function private.json_is_uuid(p jsonb) returns boolean
language sql immutable set search_path = ''
as $$
  select coalesce(jsonb_typeof(p) = 'string'
    and p #>> '{}' ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', false)
$$;

create function private.json_is_currency(p jsonb) returns boolean
language sql stable set search_path = ''
as $$
  select jsonb_typeof(p) is not distinct from 'string'
    and exists (select from private.currencies where code::text = p #>> '{}')
$$;

-- Tables. ---------------------------------------------------------------------------------------------

create table public.groups (
  id uuid primary key,
  name text check (private.is_line(name, 80)),
  type text not null check (type in ('trip', 'home', 'couple', 'other', 'direct')),
  default_currency char(3) not null references private.currencies (code),
  simplify_debts boolean not null default false,
  created_by uuid not null references public.profiles (id),
  -- Rises by one with every change of anything in the group. Whoever raises it holds the lock on this row until
  -- the end, so the numbers become visible in their order.
  rev bigint not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(), -- of the name, type, currency and simplify_debts, not of rev
  deleted_at timestamptz,
  -- "direct" is the hidden group of two friends. The app shows the name of the friend.
  check ((type = 'direct') = (name is null))
);
alter table public.groups enable row level security;

create table public.group_members (
  id uuid primary key,
  group_id uuid not null references public.groups (id),
  user_id uuid references public.profiles (id),
  placeholder_name text check (private.is_line(placeholder_name, 50)),
  -- The name on the day somebody left. The group does not see later ones.
  left_name text check (private.is_line(left_name, 50)),
  role text not null default 'member' check (role in ('owner', 'member')),
  joined_at timestamptz not null default now(),
  rev bigint not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz, -- left or was removed
  unique (id, group_id), -- for foreign keys that keep members of other groups out
  unique (group_id, user_id),
  check (num_nonnulls(user_id, placeholder_name) = 1),
  check (left_name is null or (user_id is not null and deleted_at is not null)),
  check (role = 'member' or (user_id is not null and deleted_at is null))
);
create index on public.group_members (user_id);
create unique index group_members_one_owner on public.group_members (group_id) where role = 'owner';
alter table public.group_members enable row level security;

-- Who may read. ---------------------------------------------------------------------------------------

-- The groups in which the signed-in person is active. The status of the account counts too: a token stays valid
-- for up to an hour after the account was disabled or deleted.
create function private.my_group_ids() returns setof uuid
language sql stable security definer set search_path = ''
as $$
  select g.id
  from public.profiles p
  join public.group_members m on m.user_id = p.id and m.deleted_at is null
  join public.groups g on g.id = m.group_id and g.deleted_at is null
  where p.id = auth.uid() and p.status = 'active'
$$;
grant execute on function private.my_group_ids() to authenticated;

create function private.is_group_member(p_group_id uuid) returns boolean
language sql stable security definer set search_path = ''
as $$ select exists (select from private.my_group_ids() as id where id = p_group_id) $$;

-- Policies use this form and not is_group_member: "array(select ...)" runs once per query, not once per row,
-- and the index still works.
create policy "my groups" on public.groups for select to authenticated
  using (id = any (array(select private.my_group_ids())));
create policy "members of my groups" on public.group_members for select to authenticated
  using (group_id = any (array(select private.my_group_ids())));
grant select on public.groups, public.group_members to authenticated;

-- Steps that writes in a group share. -----------------------------------------------------------------
-- Locks are always taken in the same order, so that no two writes can wait for each other for ever: the own
-- profile (begin_write), then groups by id.

-- Locks the group, makes sure that the caller is an active member, and returns the group as it is now.
create function private.lock_group(p_group_id uuid) returns public.groups
language plpgsql set search_path = ''
as $$
declare
  v_group public.groups;
begin
  select * into v_group from public.groups where id = p_group_id for no key update;
  -- Not in the statement above: while it waits for the lock, it still sees a member who is just being removed.
  if not private.is_group_member(p_group_id) then
    raise sqlstate 'PT403' using message = 'not_a_member';
  end if;
  return v_group;
end
$$;

-- The next number of the group. Also locks it.
create function private.next_rev(p_group_id uuid) returns bigint
language sql set search_path = ''
as $$ update public.groups set rev = rev + 1 where id = p_group_id returning rev $$;

-- begin_write counts every request as one write. This adds the rest for one that is as much work as many, so that the
-- daily limit also limits how much one person can store. Call it before the first large write.
create function private.count_extra_writes(p_extra int) returns void
language plpgsql set search_path = ''
as $$
declare
  v_writes int;
begin
  update private.daily_writes set writes = writes + p_extra
  where user_id = auth.uid() and day = (now() at time zone 'utc')::date
  returning writes into strict v_writes;
  if v_writes > 2000 then
    raise sqlstate 'PT429' using message = 'daily_limit';
  end if;
end
$$;

-- The groups in which somebody is active, without the hidden groups of two friends. A new name and a deleted account
-- lock all groups of a person until they are done, and sync_overview lists them all. So the number needs an end.
create function private.group_count(p_user_id uuid) returns bigint
language sql stable set search_path = ''
as $$
  select count(*) from public.group_members m
  join public.groups g on g.id = m.group_id
  where m.user_id = p_user_id and m.deleted_at is null and g.deleted_at is null and g.type <> 'direct'
$$;

-- The same person has the same id in a group on every device, so two phones that add them offline add one row.
create function private.member_id(p_group_id uuid, p_user_id uuid) returns uuid
language sql immutable set search_path = ''
as $$ select extensions.uuid_generate_v5(p_group_id, p_user_id::text) $$;

-- For a group that has just lost its owner: the person who joined first takes over. Placeholders cannot, and
-- neither can deleted accounts. When nobody is left, the group is deleted.
create function private.pass_on_group(p_group_id uuid, p_rev bigint) returns void
language plpgsql set search_path = ''
as $$
begin
  update public.group_members set role = 'owner', rev = p_rev, updated_at = now()
  where id = (
    select m.id from public.group_members m
    join public.profiles p on p.id = m.user_id
    where m.group_id = p_group_id and m.deleted_at is null and p.status <> 'deleted'
    order by m.joined_at, m.id
    limit 1
  );
  if not found then
    update public.groups set deleted_at = now() where id = p_group_id and deleted_at is null;
  end if;
end
$$;

-- save_group. -----------------------------------------------------------------------------------------

create function private.save_group(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_answer jsonb := private.begin_write(p_op_id, p_device_id, p_device_seq, p);
  v_id uuid;
  v_new boolean;
  v_group public.groups;
begin
  if v_answer is not null then
    return v_answer;
  end if;
  if not private.json_is_uuid(p -> 'id') then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;
  v_id := (p ->> 'id')::uuid;

  -- The app gives a new group a random id: version 4. The server makes other versions, for hidden groups.
  v_new := uuid_extract_version(v_id) is not distinct from 4
    and not exists (select from public.groups where id = v_id);
  if not v_new then
    v_group := private.lock_group(v_id);
  end if;
  if not private.accept_counter(p_device_id, v_id, p_device_seq) then
    return private.finish_write(p_op_id, 'stale', v_group.rev);
  end if;

  if exists (
      select from jsonb_each(p)
      where not case key
        when 'id' then true
        when 'name' then private.json_is_line(value, 80)
        when 'type' then value in ('"trip"', '"home"', '"couple"', '"other"')
        when 'default_currency' then private.json_is_currency(value)
        when 'simplify_debts' then jsonb_typeof(value) = 'boolean'
        else false
      end
    )
    or (v_new and not p ?& array['name', 'type', 'default_currency'])
    or (v_group.type = 'direct' and p - array['id', 'default_currency'] <> '{}')
  then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;

  if v_new then
    insert into public.groups (id, name, type, default_currency, simplify_debts, created_by)
    values (v_id, btrim(p ->> 'name'), p ->> 'type', p ->> 'default_currency',
      coalesce((p ->> 'simplify_debts')::boolean, false), v_user)
    on conflict do nothing;
    -- Somebody else took this id a moment ago.
    if not found then
      raise sqlstate 'PT403' using message = 'not_a_member';
    end if;
    insert into public.group_members (id, group_id, user_id, role, rev)
    values (private.member_id(v_id, v_user), v_id, v_user, 'owner', 1);
    if private.group_count(v_user) > 500 then
      raise sqlstate 'PT409' using message = 'too_many_groups';
    end if;
    return private.finish_write(p_op_id, 'ok', 1);
  end if;

  update public.groups
  set name = coalesce(btrim(p ->> 'name'), name),
    type = coalesce(p ->> 'type', type),
    default_currency = coalesce(p ->> 'default_currency', default_currency),
    simplify_debts = coalesce((p ->> 'simplify_debts')::boolean, simplify_debts),
    rev = rev + 1,
    updated_at = now()
  where id = v_id
  returning rev into v_group.rev;
  return private.finish_write(p_op_id, 'ok', v_group.rev);
end
$$;

create function api.save_group(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language sql security invoker set search_path = ''
as $$ select private.save_group(p_op_id, p_device_id, p_device_seq, p) $$;

grant execute on function
  api.save_group(uuid, uuid, bigint, jsonb), private.save_group(uuid, uuid, bigint, jsonb)
  to authenticated;

-- save_group_member. ----------------------------------------------------------------------------------

create function private.save_group_member(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_answer jsonb := private.begin_write(p_op_id, p_device_id, p_device_seq, p);
  v_id uuid;
  v_group public.groups;
  v_member public.group_members;
  v_rev bigint;
begin
  if v_answer is not null then
    return v_answer;
  end if;
  if not (private.json_is_uuid(p -> 'group_id') and private.json_is_uuid(p -> 'id')) then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;
  v_id := (p ->> 'id')::uuid;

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
        when 'user_id' then private.json_is_uuid(value)
        when 'placeholder_name' then private.json_is_line(value, 50)
        else false
      end
    )
    or (p ? 'user_id') = (p ? 'placeholder_name')
    or v_group.type = 'direct'
  then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;

  if p ? 'user_id' then
    if v_id <> private.member_id(v_group.id, (p ->> 'user_id')::uuid) then
      raise sqlstate 'PT422' using message = 'invalid_payload';
    end if;
    -- Only a friend can add somebody, and there are no friendships yet.
    if v_member.id is null or v_member.deleted_at is not null then
      raise sqlstate 'PT403' using message = 'not_a_friend';
    end if;
    return private.finish_write(p_op_id, 'ok', v_member.rev);
  end if;

  -- The id of a placeholder is random, so it can never be the id of a person with an account.
  if uuid_extract_version(v_id) is distinct from 4 then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;
  v_rev := private.next_rev(v_group.id);
  if v_member.id is not null then
    update public.group_members
    set placeholder_name = btrim(p ->> 'placeholder_name'),
      joined_at = case when deleted_at is null then joined_at else now() end,
      deleted_at = null,
      rev = v_rev,
      updated_at = now()
    where id = v_id;
  else
    insert into public.group_members (id, group_id, placeholder_name, rev)
    values (v_id, v_group.id, btrim(p ->> 'placeholder_name'), v_rev)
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
  return private.finish_write(p_op_id, 'ok', v_rev);
end
$$;

create function api.save_group_member(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language sql security invoker set search_path = ''
as $$ select private.save_group_member(p_op_id, p_device_id, p_device_seq, p) $$;

grant execute on function
  api.save_group_member(uuid, uuid, bigint, jsonb), private.save_group_member(uuid, uuid, bigint, jsonb)
  to authenticated;

-- save_profile: now with the list of currencies, and a new name reaches the groups. ---------------------

-- Every group in which the caller is active gets a new number, and so does their row in it. That is how the others
-- get the new name. It counts as one more write for each group, but never for more than 200, because friends can add
-- a person to groups without asking.
create function private.announce_profile() returns void
language plpgsql set search_path = ''
as $$
declare
  v_group_ids uuid[] := array(select id from private.my_group_ids() as id order by id);
  v_group_id uuid;
  v_rev bigint;
begin
  perform private.count_extra_writes(least(cardinality(v_group_ids), 200));
  foreach v_group_id in array v_group_ids loop
    v_rev := private.next_rev(v_group_id);
    update public.group_members set rev = v_rev
    where group_id = v_group_id and user_id = auth.uid() and deleted_at is null;
  end loop;
end
$$;

create or replace function private.save_profile(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_answer jsonb := private.begin_write(p_op_id, p_device_id, p_device_seq, p);
  v_old_name text;
  v_new_name text;
begin
  if v_answer is not null then
    return v_answer;
  end if;
  if not private.accept_counter(p_device_id, v_user, p_device_seq) then
    return private.finish_write(p_op_id, 'stale');
  end if;

  -- Only these keys, each with the right type. The language may be cleared: the app then follows the
  -- device. The picture comes with its upload.
  if exists (
    select from jsonb_each(p)
    where not case key
      when 'display_name' then private.json_is_line(value, 50)
      when 'default_currency' then private.json_is_currency(value)
      when 'locale' then jsonb_typeof(value) in ('string', 'null')
      else false
    end
  ) then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;

  select display_name into v_old_name from public.profiles where id = v_user;
  begin
    update public.profiles
    set display_name = coalesce(btrim(p ->> 'display_name'), display_name),
      default_currency = coalesce(p ->> 'default_currency', default_currency),
      locale = case when p ? 'locale' then p ->> 'locale' else locale end,
      updated_at = now()
    where id = v_user
    returning display_name into v_new_name;
  exception
    -- The check of the table knows the form of a language. Its own message would show the whole row.
    when check_violation then
      raise sqlstate 'PT422' using message = 'invalid_payload';
  end;

  if v_new_name is distinct from v_old_name then
    perform private.announce_profile();
  end if;
  return private.finish_write(p_op_id, 'ok');
end
$$;

-- A deleted account. ----------------------------------------------------------------------------------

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

-- The members of a group with the names and pictures the caller may see. For somebody who left, that is the
-- name of that day and no picture. A deleted account has neither: the app shows "Deleted user".
create function private.members_with_names(p_group_id uuid) returns jsonb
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
      'avatar_path', case when m.deleted_at is null then p.avatar_path end,
      'role', m.role,
      'rev', m.rev,
      'deleted_at', m.deleted_at
    ) order by m.id
  )
  from public.group_members m
  left join public.profiles p on p.id = m.user_id
  where private.is_group_member(p_group_id) and m.group_id = p_group_id
$$;

-- The policies let through only the own groups, and none for an account that is not active.
-- Friends and requests follow: their lists are empty until then.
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
    'friends', '[]'::jsonb,
    'outgoing_requests', '[]'::jsonb,
    'incoming_requests', '[]'::jsonb
  )
$$;

-- Null when the policy hides the group. Expenses and payments follow: until then every answer is complete, and
-- p_after and p_limit change nothing.
-- One answer has to be one moment, so every function in here is "stable".
create function api.sync_group(p_group_id uuid, p_after bigint default 0, p_limit int default 100)
returns jsonb
language sql stable security invoker set search_path = ''
as $$
  select jsonb_build_object(
    'group', jsonb_build_object('id', id, 'name', name, 'type', type, 'default_currency', default_currency,
      'simplify_debts', simplify_debts, 'created_by', created_by, 'created_at', created_at,
      'updated_at', updated_at, 'rev', rev),
    'members', private.members_with_names(id),
    'expenses', '[]'::jsonb,
    'settlements', '[]'::jsonb,
    'next_after', rev,
    'has_more', false
  )
  from public.groups where id = p_group_id
$$;

grant execute on function api.sync_group(uuid, bigint, int), private.members_with_names(uuid)
  to authenticated;
