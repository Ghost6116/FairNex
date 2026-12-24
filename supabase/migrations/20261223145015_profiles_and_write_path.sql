-- Profiles, and the path that every write of the apps takes: docs/decisions/0004-sync-and-write-path.md.

-- Private tables of the write path. No app role has a right on them; RLS is a second barrier. ----------

-- The answer to every write, so that a repeated request gets the same one.
create table private.client_ops (
  user_id uuid not null,
  op_id uuid not null,
  status text check (status in ('ok', 'gone', 'stale')), -- null only while the write is running
  rev bigint,
  created_at timestamptz not null default now(),
  primary key (user_id, op_id)
);
alter table private.client_ops enable row level security;

-- The number of the last write from each device to each row, to recognise requests that arrive late.
create table private.device_counters (
  user_id uuid not null,
  device_id uuid not null,
  row_id uuid not null,
  last_seq bigint not null,
  updated_at timestamptz not null default now(),
  primary key (user_id, device_id, row_id)
);
alter table private.device_counters enable row level security;

-- Writes per person and day (UTC).
create table private.daily_writes (
  user_id uuid not null,
  day date not null,
  writes int not null,
  primary key (user_id, day)
);
alter table private.daily_writes enable row level security;

-- One row. A new epoch tells every device to load everything again, after a backup was restored.
create table private.sync_state (
  only_row boolean primary key default true check (only_row),
  epoch int not null default 1
);
alter table private.sync_state enable row level security;
insert into private.sync_state default values;

-- Profiles. -------------------------------------------------------------------------------------------

-- id is the id in auth.users. There is no foreign key on purpose: the profile of a deleted account stays,
-- because expenses of other people point to it.
-- There is no email address on purpose: it stays in auth.users, where other members cannot see it.
create table public.profiles (
  id uuid primary key,
  -- Null until the person has set it. No control characters, and none that turn the direction of the text
  -- after it, for example of an amount.
  display_name text check (
    char_length(display_name) between 1 and 50
    and display_name !~ '^\s|\s$|[[:cntrl:]\u2028-\u202E\u2066-\u2069]'
  ),
  avatar_path text,
  default_currency char(3) check (default_currency ~ '^[A-Z]{3}$'),
  locale text check (char_length(locale) <= 35 and locale ~ '^[a-z]{2,3}(-[A-Za-z0-9]{2,8})*$'),
  status text not null default 'active' check (status in ('active', 'disabled', 'deleted')),
  last_seen_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.profiles enable row level security;
create policy "own profile" on public.profiles for select to authenticated
  using (id = (select auth.uid()));
grant select on public.profiles to authenticated;

-- A name from the metadata of a sign-up, made to fit the rules above. Null when it is not a text or when
-- nothing is left.
create function private.name_from_metadata(p_name jsonb) returns text
language sql immutable set search_path = ''
as $$
  select substring(
    regexp_replace(p_name #>> '{}', '[[:cntrl:]\u2028-\u202E\u2066-\u2069]', '', 'g')
    from '\S(?:.{0,48}\S)?'
  )
  where jsonb_typeof(p_name) = 'string'
$$;

-- Metadata: anybody can ask for a code for somebody else's address and send metadata along, and everybody
-- can change their own. All of it comes back with every sign-in and every renewal of the session. So its size
-- is limited, and only Google and Apple are trusted with a name.
-- The sizes are those of the stored jsonb. As a text, a tiny number like 1e131071 has 131,072 digits.

-- Runs in the transaction of the sign-up. An error here blocks it, so any metadata of a normal size is fine.
create function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  -- The row is stored already, perhaps compressed. "|| '{}'" gives the full size again.
  if pg_column_size(new.raw_user_meta_data || '{}') > 10000 then
    raise sqlstate 'PT422' using message = 'metadata_too_large';
  end if;
  insert into public.profiles (id, display_name)
  values (new.id, case when new.raw_app_meta_data ->> 'provider' in ('google', 'apple') then coalesce(
    private.name_from_metadata(new.raw_user_meta_data -> 'full_name'),
    private.name_from_metadata(new.raw_user_meta_data -> 'name')
  ) end);
  return null;
end
$$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function private.handle_new_user();

-- The limit is higher than the one for a new account on purpose. Auth adds the data of Google or Apple at
-- every sign-in with them. What a stranger has put in before must not make that fail.
create function private.handle_changed_metadata() returns trigger
language plpgsql set search_path = ''
as $$
begin
  if pg_column_size(new.raw_user_meta_data) > 20000 then
    raise sqlstate 'PT422' using message = 'metadata_too_large';
  end if;
  return new;
end
$$;
create trigger on_auth_user_metadata_changed before update of raw_user_meta_data on auth.users
  for each row execute function private.handle_changed_metadata();

create function private.handle_deleted_user() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  -- First the profile: this waits for a write of the same person that is still running (begin_write).
  update public.profiles
  set status = 'deleted', display_name = null, avatar_path = null, default_currency = null,
    locale = null, last_seen_at = null, updated_at = now()
  where id = old.id;
  delete from private.client_ops where user_id = old.id;
  delete from private.device_counters where user_id = old.id;
  delete from private.daily_writes where user_id = old.id;
  return null;
end
$$;
create trigger on_auth_user_deleted after delete on auth.users
  for each row execute function private.handle_deleted_user();

-- The write path. -------------------------------------------------------------------------------------
-- Every private.save_x takes these steps, in this order:
--   1. begin_write. When it returns an answer, the request is a repeated one: return that answer.
--   2. For something in a group: lock the row of the group, then check the membership.
--   3. accept_counter. When it returns false, the request is late: finish_write with 'stale'.
--   4. Check and save the content.
--   5. finish_write.
-- An error undoes all of it, so the same operation id can be sent again.

create function private.begin_write(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language plpgsql set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_answer jsonb;
  v_writes int;
begin
  if v_user is null then
    raise sqlstate 'PT401' using message = 'not_signed_in';
  end if;

  -- The lock lets the writes of one person run one after the other. It also makes sure that the account
  -- is not disabled or deleted before this write is done.
  perform from public.profiles where id = v_user and status = 'active' for no key update;
  if not found then
    raise sqlstate 'PT403' using message = 'account_disabled';
  end if;

  if p_op_id is null or p_device_id is null or p_device_seq is null or p_device_seq < 0
    or jsonb_typeof(p) is distinct from 'object'
    -- The size of the jsonb. Never turn p into a text: a number like 1e131071 is tiny, its text is not.
    or pg_column_size(p) >= 65536
  then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;

  insert into private.client_ops (user_id, op_id) values (v_user, p_op_id) on conflict do nothing;
  if not found then
    select jsonb_build_object('status', status, 'rev', rev) into strict v_answer
    from private.client_ops where user_id = v_user and op_id = p_op_id;
    return v_answer;
  end if;

  insert into private.daily_writes as d (user_id, day, writes)
  values (v_user, (now() at time zone 'utc')::date, 1)
  on conflict (user_id, day) do update set writes = d.writes + 1
  returning writes into v_writes;
  if v_writes > 2000 then
    raise sqlstate 'PT429' using message = 'daily_limit';
  end if;

  return null;
end
$$;

-- Remembers the counter of this device for this row. False when a newer request was here before.
create function private.accept_counter(p_device_id uuid, p_row_id uuid, p_device_seq bigint)
returns boolean
language plpgsql set search_path = ''
as $$
begin
  insert into private.device_counters as c (user_id, device_id, row_id, last_seq)
  values (auth.uid(), p_device_id, p_row_id, p_device_seq)
  on conflict (user_id, device_id, row_id) do update
    set last_seq = excluded.last_seq, updated_at = now()
    where c.last_seq <= excluded.last_seq;
  return found;
end
$$;

-- Stores the answer and returns it. p_rev is the number the row has now, null for a row without one.
create function private.finish_write(p_op_id uuid, p_status text, p_rev bigint default null)
returns jsonb
language sql set search_path = ''
as $$
  update private.client_ops set status = p_status, rev = p_rev
  where user_id = auth.uid() and op_id = p_op_id
  returning jsonb_build_object('status', status, 'rev', rev)
$$;

create function private.purge_sync_log() returns void
language sql set search_path = ''
as $$
  delete from private.client_ops where created_at < now() - interval '90 days';
  delete from private.device_counters where updated_at < now() - interval '90 days';
  delete from private.daily_writes where day < (now() at time zone 'utc')::date - 90;
$$;
select cron.schedule('purge-sync-log', '17 3 * * *', 'select private.purge_sync_log()');

-- save_profile. ---------------------------------------------------------------------------------------

create function private.save_profile(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_answer jsonb := private.begin_write(p_op_id, p_device_id, p_device_seq, p);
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
      when 'display_name' then jsonb_typeof(value) = 'string'
      when 'default_currency' then jsonb_typeof(value) = 'string' and value #>> '{}' ~ '^[A-Z]{3}$'
      when 'locale' then jsonb_typeof(value) in ('string', 'null')
      else false
    end
  ) then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;

  begin
    update public.profiles
    set display_name = case when p ? 'display_name' then btrim(p ->> 'display_name')
        else display_name end,
      default_currency = case when p ? 'default_currency' then p ->> 'default_currency'
        else default_currency end,
      locale = case when p ? 'locale' then p ->> 'locale' else locale end,
      updated_at = now()
    where id = v_user;
  exception
    -- The checks of the table know the rules for the texts. Their own message would show the whole row.
    when check_violation then
      raise sqlstate 'PT422' using message = 'invalid_payload';
  end;
  return private.finish_write(p_op_id, 'ok');
end
$$;

create function public.save_profile(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language sql security invoker set search_path = ''
as $$ select private.save_profile(p_op_id, p_device_id, p_device_seq, p) $$;

grant execute on function
  public.save_profile(uuid, uuid, bigint, jsonb), private.save_profile(uuid, uuid, bigint, jsonb)
  to authenticated;

-- What the app asks for first. Groups, friends and requests follow. ------------------------------------

create function private.sync_epoch() returns int
language sql stable security definer set search_path = ''
as $$ select epoch from private.sync_state $$;

create function public.sync_overview() returns jsonb
language sql stable security invoker set search_path = ''
as $$
  select jsonb_build_object(
    'epoch', private.sync_epoch(),
    'me', (
      select jsonb_build_object('id', id, 'display_name', display_name, 'avatar_path', avatar_path,
        'default_currency', default_currency, 'locale', locale, 'status', status)
      from public.profiles where id = (select auth.uid())
    )
  )
$$;

grant execute on function public.sync_overview(), private.sync_epoch() to authenticated;
