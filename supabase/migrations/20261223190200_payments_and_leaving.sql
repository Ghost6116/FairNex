-- add_settlement, remove_group_member and delete_group. The keys, the order of the checks and their errors:
-- docs/SYNC_CONTRACT.md, section 3.

-- add_settlement: a payment, or the undo of one. ------------------------------------------------------

create function private.add_settlement(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_answer jsonb := private.begin_write(p_op_id, p_device_id, p_device_seq, p);
  v_id uuid;
  v_group public.groups;
  v_old_rev bigint;
  v_undone public.settlements;
  v_new public.settlements;
begin
  if v_answer is not null then
    return v_answer;
  end if;
  if not (private.json_is_uuid(p -> 'group_id') and private.json_is_uuid(p -> 'id')) then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;
  v_id := (p ->> 'id')::uuid;

  v_group := private.lock_group((p ->> 'group_id')::uuid);
  select rev into v_old_rev from public.settlements where id = v_id and group_id = v_group.id;
  if not private.accept_counter(p_device_id, v_id, p_device_seq) then
    return private.finish_write(p_op_id, 'stale', v_old_rev);
  end if;

  -- The same payment again, or the same undo from another phone. Never a second row, never a change.
  if v_old_rev is not null then
    return private.finish_write(p_op_id, 'ok', v_old_rev);
  end if;
  if exists (select from public.settlements where id = v_id) then -- in another group
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;

  if p ? 'reverses_id' then
    if p - array['id', 'group_id', 'reverses_id'] <> '{}' or not private.json_is_uuid(p -> 'reverses_id') then
      raise sqlstate 'PT422' using message = 'invalid_payload';
    end if;
    select * into v_undone from public.settlements
    where id = (p ->> 'reverses_id')::uuid and group_id = v_group.id;
    if not found then
      raise sqlstate 'PT404' using message = 'payment_not_found';
    end if;
    -- An undo cannot be undone. And its id comes from the payment, so that two phones make the same row.
    if v_undone.reverses_id is not null
      or v_id <> extensions.uuid_generate_v5(v_undone.id, 'reversal')
    then
      raise sqlstate 'PT422' using message = 'invalid_payload';
    end if;
    v_new.from_member := v_undone.to_member;
    v_new.to_member := v_undone.from_member;
    v_new.amount_minor := v_undone.amount_minor;
    v_new.currency := v_undone.currency;
    v_new.method := v_undone.method;
    v_new.settled_on := v_undone.settled_on;
    v_new.reverses_id := v_undone.id;
  else
    if not p ?& array['from_member', 'to_member', 'amount_minor', 'currency', 'method', 'settled_on']
      or exists (
        select from jsonb_each(p)
        where not case key
          when 'id' then true
          when 'group_id' then true
          when 'from_member' then private.json_is_uuid(value)
          when 'to_member' then private.json_is_uuid(value) and value <> p -> 'from_member'
          when 'amount_minor' then private.json_is_int(value, 1, 1000000000000)
          when 'currency' then private.json_is_currency(value)
          when 'method' then value in ('"cash"', '"upi"', '"bank"', '"paypal"', '"other"')
          when 'note' then value = 'null' or private.json_is_line(value, 200)
          when 'settled_on' then private.json_is_day(value)
          else false
        end
      )
      or uuid_extract_version(v_id) is distinct from 4
    then
      raise sqlstate 'PT422' using message = 'invalid_payload';
    end if;
    if p ->> 'currency' <> v_group.default_currency then
      raise sqlstate 'PT409' using message = 'currency_mismatch';
    end if;
    v_new.from_member := (p ->> 'from_member')::uuid;
    v_new.to_member := (p ->> 'to_member')::uuid;
    v_new.amount_minor := (p -> 'amount_minor')::bigint;
    v_new.currency := v_group.default_currency;
    v_new.method := p ->> 'method';
    v_new.note := btrim(p ->> 'note');
    v_new.settled_on := (p ->> 'settled_on')::date;
    if (
      select count(*) from public.group_members
      where id in (v_new.from_member, v_new.to_member) and group_id = v_group.id
    ) < 2 then
      raise sqlstate 'PT404' using message = 'member_not_found';
    end if;
  end if;

  if exists (
    select from public.group_members
    where id in (v_new.from_member, v_new.to_member) and deleted_at is not null
  ) then
    raise sqlstate 'PT409' using message = 'member_left';
  end if;

  v_new.rev := private.next_rev(v_group.id);
  insert into public.settlements (id, group_id, from_member, to_member, amount_minor, currency, method, note,
    settled_on, reverses_id, created_by, rev)
  values (v_id, v_group.id, v_new.from_member, v_new.to_member, v_new.amount_minor, v_new.currency,
    v_new.method, v_new.note, v_new.settled_on, v_new.reverses_id, auth.uid(), v_new.rev)
  on conflict do nothing;
  -- Somebody has just used this id in another group.
  if not found then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;
  return private.finish_write(p_op_id, 'ok', v_new.rev);
end
$$;

create function api.add_settlement(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language sql security invoker set search_path = ''
as $$ select private.add_settlement(p_op_id, p_device_id, p_device_seq, p) $$;

grant execute on function
  api.add_settlement(uuid, uuid, bigint, jsonb), private.add_settlement(uuid, uuid, bigint, jsonb)
  to authenticated;

-- What only the owner may do. -------------------------------------------------------------------------

create function private.is_group_owner(p_group_id uuid) returns boolean
language sql stable set search_path = ''
as $$
  select exists (
    select from public.group_members
    where group_id = p_group_id and user_id = auth.uid() and role = 'owner'
  )
$$;

-- remove_group_member: leaving, or removing somebody else. --------------------------------------------

create function private.remove_group_member(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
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

  if p - array['group_id', 'id'] <> '{}' or v_group.type = 'direct' then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;
  if v_member.id is null then
    raise sqlstate 'PT404' using message = 'member_not_found';
  end if;
  if v_member.deleted_at is not null then
    return private.finish_write(p_op_id, 'gone', v_member.rev);
  end if;
  if v_member.user_id is distinct from auth.uid() and not private.is_group_owner(v_group.id) then
    raise sqlstate 'PT403' using message = 'not_owner';
  end if;
  -- The group is locked, so no expense and no payment can change the balance from here on.
  if (select net_minor from private.group_nets(v_group.id) where member_id = v_id) <> 0 then
    raise sqlstate 'PT409' using message = 'member_has_balance';
  end if;

  v_rev := private.next_rev(v_group.id);
  update public.group_members
  set deleted_at = now(),
    role = 'member',
    left_name = (select display_name from public.profiles where id = v_member.user_id),
    rev = v_rev,
    updated_at = now()
  where id = v_id;
  if v_member.role = 'owner' then
    perform private.pass_on_group(v_group.id, v_rev);
  end if;
  return private.finish_write(p_op_id, 'ok', v_rev);
end
$$;

create function api.remove_group_member(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language sql security invoker set search_path = ''
as $$ select private.remove_group_member(p_op_id, p_device_id, p_device_seq, p) $$;

grant execute on function
  api.remove_group_member(uuid, uuid, bigint, jsonb), private.remove_group_member(uuid, uuid, bigint, jsonb)
  to authenticated;

-- delete_group. ---------------------------------------------------------------------------------------

create function private.delete_group(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_answer jsonb := private.begin_write(p_op_id, p_device_id, p_device_seq, p);
  v_group public.groups;
begin
  if v_answer is not null then
    return v_answer;
  end if;
  if not private.json_is_uuid(p -> 'group_id') then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;

  v_group := private.lock_group((p ->> 'group_id')::uuid);
  if not private.accept_counter(p_device_id, v_group.id, p_device_seq) then
    return private.finish_write(p_op_id, 'stale', v_group.rev);
  end if;
  if p - 'group_id' <> '{}' or v_group.type = 'direct' then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;
  if not private.is_group_owner(v_group.id) then
    raise sqlstate 'PT403' using message = 'not_owner';
  end if;

  -- Its rows stay. No policy shows them any more, and lock_group refuses every write.
  update public.groups set deleted_at = now(), rev = rev + 1 where id = v_group.id returning rev into v_group.rev;
  return private.finish_write(p_op_id, 'ok', v_group.rev);
end
$$;

create function api.delete_group(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language sql security invoker set search_path = ''
as $$ select private.delete_group(p_op_id, p_device_id, p_device_seq, p) $$;

grant execute on function
  api.delete_group(uuid, uuid, bigint, jsonb), private.delete_group(uuid, uuid, bigint, jsonb)
  to authenticated;
