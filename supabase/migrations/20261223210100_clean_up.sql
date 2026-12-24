-- The daily cleaning: what nobody can open or needs any more is deleted for good. The rules and their reasons:
-- docs/SYNC_CONTRACT.md, section 3, "What is deleted for good".

-- The ids of groups that are gone. A phone that was offline for months can still have such a group. Without this list,
-- its next change would make the group again.
create table private.removed_groups (
  id uuid primary key
);
alter table private.removed_groups enable row level security;

-- When a row is deleted, Postgres looks for rows that point to it. Without these indexes it reads whole tables, once
-- for every member, expense and group.
create index on public.expense_payers (member_id);
create index on public.expense_splits (member_id);
create index on public.expense_item_members (member_id);
create index on public.comments (expense_id);
create index on public.friendships (direct_group_id);

-- Three jobs, so that an error or a time limit in one does not undo the others. Each run does a small part of the work
-- and is a transaction of its own; the rest follows in the next one. A run never waits: a row that somebody is using
-- stays for later.

-- Accounts that never confirmed their address, 30 days after they were made. The trigger on auth.users does the rest.
-- Not while somebody may be typing a code: it is valid for 10 minutes.
create function private.clean_up_accounts(p_rows int default 1000) returns void
language sql set search_path = ''
as $$
  delete from auth.users where id = any (array(
    select id from auth.users
    where confirmed_at is null and last_sign_in_at is null and created_at < now() - interval '30 days'
      and coalesce(greatest(confirmation_sent_at, recovery_sent_at) < now() - interval '1 hour', true)
    limit p_rows
    for update skip locked
  ));
$$;

-- Requests older than 90 days, open or withdrawn. Only their age counts: if anything else did, the person who asked
-- could learn something about the address. And all friendships of deleted accounts.
create function private.clean_up_friendships(p_rows int default 1000) returns void
language sql set search_path = ''
as $$
  delete from public.friendships where id = any (array(
    select f.id from public.friendships f
    where (f.status = 'pending' and f.created_at < now() - interval '90 days')
      or exists (select from public.profiles p where p.id in (f.user_id, f.friend_id) and p.status = 'deleted')
    limit p_rows
    for update of f skip locked
  ));
$$;

-- Groups that can never be opened again, with everything in them. A large one takes several runs. Nobody can open it
-- any more, so nobody sees that a part is missing.
-- The two limits are for each kind of row: p_large for groups and expenses, which can have over a thousand rows each,
-- and p_small for payments and rows of the log.
create function private.clean_up_groups(p_large int default 100, p_small int default 1000) returns void
language plpgsql set search_path = ''
as $$
declare
  v_groups uuid[];
  v_expenses uuid[];
begin
  v_groups := array(
    select g.id from public.groups g
    where
      -- 90 days after the owner deleted them or the last person left. Never the hidden group of two friends: it opens
      -- again when they become friends again.
      (g.type <> 'direct' and g.deleted_at < now() - interval '90 days')
      -- At once when somebody in it has deleted the account, and nobody with an account is left in it. A disabled
      -- account can come back, so it counts. A closed hidden group needs both accounts to open again.
      or (
        exists (
          select from public.group_members m join public.profiles p on p.id = m.user_id
          where m.group_id = g.id and p.status = 'deleted'
        )
        and (
          (g.type = 'direct' and g.deleted_at is not null)
          or not exists (
            select from public.group_members m join public.profiles p on p.id = m.user_id
            where m.group_id = g.id and m.deleted_at is null and p.status <> 'deleted'
          )
        )
      )
    -- In a new order each time. The first ones get the most done, and a very large group must not hold up all others.
    order by random()
    limit p_large
    for update skip locked
  );

  v_expenses := array(
    select e.id from unnest(v_groups) as g (id)
    cross join lateral (select id from public.expenses where group_id = g.id limit p_large) as e
    limit p_large
  );
  delete from public.comments where expense_id = any (v_expenses);
  delete from public.expense_item_members where expense_id = any (v_expenses);
  delete from public.expense_items where expense_id = any (v_expenses);
  delete from public.expense_payers where expense_id = any (v_expenses);
  delete from public.expense_splits where expense_id = any (v_expenses);
  delete from public.expenses where id = any (v_expenses);
  -- An undo before the payment that it points to.
  delete from public.settlements where id = any (array(
    select s.id from unnest(v_groups) as g (id)
    cross join lateral (
      select id from public.settlements where group_id = g.id order by reverses_id is null limit p_small
    ) as s
    limit p_small
  ));
  delete from public.activity_log where id = any (array(
    select l.id from unnest(v_groups) as g (id)
    cross join lateral (select id from public.activity_log where group_id = g.id limit p_small) as l
    limit p_small
  ));

  -- The groups that are empty by now. The others follow in a later run.
  v_groups := array(
    select g.id from unnest(v_groups) as g (id)
    where not exists (select from public.expenses where group_id = g.id)
      and not exists (select from public.settlements where group_id = g.id)
      and not exists (select from public.activity_log where group_id = g.id)
      and not exists (select from public.friendships where direct_group_id = g.id)
  );
  -- Hidden groups are not in the list: only the server makes them, from two accounts.
  insert into private.removed_groups (id)
  select id from public.groups where id = any (v_groups) and type <> 'direct'
  on conflict do nothing;
  delete from public.group_members where group_id = any (v_groups);
  delete from public.groups where id = any (v_groups);
end
$$;

-- A group waits for the friendships that point to it, so the jobs start one after the other.
select cron.schedule('clean-up-accounts', '0-59/5 1-2 * * *', 'select private.clean_up_accounts()');
select cron.schedule('clean-up-friendships', '1-59/5 1-2 * * *', 'select private.clean_up_friendships()');
select cron.schedule('clean-up-groups', '2-59/5 1-4 * * *', 'select private.clean_up_groups()');

-- save_group: the id of a group that is gone gets the same answer as before it was gone. -----------------

create or replace function private.save_group(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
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
    and not exists (select from public.groups where id = v_id)
    and not exists (select from private.removed_groups where id = v_id);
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

-- A deleted account: the cleaning may be removing one of its groups at the same moment. ------------------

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
    -- The cleaning has removed the group while this waited for it.
    continue when v_rev is null;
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
