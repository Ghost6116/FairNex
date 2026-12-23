-- save_expense. The keys, the order of the checks and their errors: docs/SYNC_CONTRACT.md, section 3.

-- The form of a payload. ------------------------------------------------------------------------------
-- Like the functions for one value in the file about groups: false, never null, also for a missing key.

-- A whole number. Compared as numeric, because it can be too large for a bigint.
create function private.json_is_int(p jsonb, p_min bigint, p_max bigint) returns boolean
language sql immutable set search_path = ''
as $$
  select case when jsonb_typeof(p) = 'number'
    then p::numeric between p_min and p_max and p::numeric = trunc(p::numeric)
    else false
  end
$$;

-- A real date from 1900 to 2199. Postgres itself would also take "today", "infinity" and other forms.
create function private.json_is_day(p jsonb) returns boolean
language sql stable set search_path = ''
as $$
  select coalesce(jsonb_typeof(p) = 'string' and p #>> '{}' ~ '^(19|20|21)[0-9]{2}-[0-9]{2}-[0-9]{2}$'
    and pg_input_is_valid(p #>> '{}', 'date'), false)
$$;

-- A list of at most 100.
create function private.json_is_list(p jsonb, p_min int) returns boolean
language sql immutable set search_path = ''
as $$
  select case when jsonb_typeof(p) = 'array' then jsonb_array_length(p) between p_min and 100 else false end
$$;

-- An object with exactly these keys.
create function private.json_has_keys(p jsonb, p_keys text[]) returns boolean
language sql immutable set search_path = ''
as $$
  select case when jsonb_typeof(p) = 'object' then p ?& p_keys and p - p_keys = '{}' else false end
$$;

-- The sum of one key over a list of objects, for example of what everybody paid. Null when it is null in all of them.
create function private.json_sum(p_list jsonb, p_key text) returns numeric
language sql immutable set search_path = ''
as $$ select sum((element ->> p_key)::numeric) from jsonb_array_elements(p_list) as element $$;

-- A complete expense. Who the people are and whether the sums fit comes later: those have their own errors.
create function private.json_is_expense(p jsonb) returns boolean
language plpgsql stable set search_path = ''
as $$
declare
  v_method text;
begin
  -- Three steps, because each one relies on the one before. Inside one condition Postgres picks the order.
  if not p ?& array['description', 'total_minor', 'currency', 'split_method', 'expense_date', 'payers', 'splits',
      'items']
    or exists (
      select from jsonb_each(p)
      where not case key
        when 'id' then true
        when 'group_id' then true
        when 'description' then private.json_is_line(value, 200)
        when 'total_minor' then private.json_is_int(value, 1, 1000000000000)
        when 'currency' then private.json_is_currency(value)
        when 'split_method' then
          value in ('"equal"', '"exact"', '"percent"', '"shares"', '"adjustment"', '"itemized"')
        when 'expense_date' then private.json_is_day(value)
        when 'payers' then private.json_is_list(value, 1)
        when 'splits' then private.json_is_list(value, 1)
        when 'items' then private.json_is_list(value, 0)
        when 'deleted' then jsonb_typeof(value) = 'boolean'
        else false
      end
    )
  then
    return false;
  end if;

  v_method := p ->> 'split_method';
  if exists (
      select from jsonb_array_elements(p -> 'payers') as payer
      where not (private.json_has_keys(payer, '{member_id, paid_minor}')
        and private.json_is_uuid(payer -> 'member_id')
        and private.json_is_int(payer -> 'paid_minor', 0, 1000000000000))
    )
    or exists (
      select from jsonb_array_elements(p -> 'splits') as split
      where not (private.json_has_keys(split, '{member_id, owed_minor, weight}')
        and private.json_is_uuid(split -> 'member_id')
        and private.json_is_int(split -> 'owed_minor', 0, 1000000000000)
        and case v_method
          when 'percent' then private.json_is_int(split -> 'weight', 0, 10000) -- basis points
          when 'shares' then private.json_is_int(split -> 'weight', 0, 1000000)
          when 'adjustment' then private.json_is_int(split -> 'weight', -1000000000000, 1000000000000)
          else split -> 'weight' = 'null'
        end)
    )
    or exists (
      select from jsonb_array_elements(p -> 'items') as item
      where not (private.json_has_keys(item, '{label, amount_minor, member_ids}')
        and private.json_is_line(item -> 'label', 100)
        and private.json_is_int(item -> 'amount_minor', 1, 1000000000000)
        and private.json_is_list(item -> 'member_ids', 1))
    )
  then
    return false;
  end if;

  return
    -- Nobody is twice in a list.
    (select count(*) = count(distinct payer -> 'member_id') from jsonb_array_elements(p -> 'payers') as payer)
    and (select count(*) = count(distinct split -> 'member_id') from jsonb_array_elements(p -> 'splits') as split)
    and not exists (
      select from jsonb_array_elements(p -> 'items') as item
      where jsonb_array_length(item -> 'member_ids')
        <> (select count(distinct id) from jsonb_array_elements(item -> 'member_ids') as id)
    )
    and case v_method
      when 'percent' then private.json_sum(p -> 'splits', 'weight') = 10000
      when 'shares' then private.json_sum(p -> 'splits', 'weight') > 0
      when 'adjustment' then private.json_sum(p -> 'splits', 'weight') <= (p -> 'total_minor')::numeric
      else true
    end
    -- The people of the items are exactly those with a split, so there is at least one item, and the ids in the
    -- items have the right form too.
    and case v_method
      when 'itemized' then
        array(
          select distinct id from jsonb_array_elements(p -> 'items') as item
          cross join lateral jsonb_array_elements(item -> 'member_ids') as id
          order by id
        ) = array(
          select split -> 'member_id' as id from jsonb_array_elements(p -> 'splits') as split order by id
        )
      else p -> 'items' = '[]'
    end;
end
$$;

-- The content of an expense. --------------------------------------------------------------------------
-- The eight keys of a payload that describe it. People come sorted by id, items in their order, and no text has
-- spaces around it. So equal content is equal jsonb.

-- What is stored. Null when there is no such expense.
create function private.expense_content(p_expense_id uuid) returns jsonb
language sql stable set search_path = ''
as $$
  select jsonb_build_object(
    'description', e.description, 'total_minor', e.total_minor, 'currency', e.currency,
    'split_method', e.split_method, 'expense_date', e.expense_date,
    'payers', (
      select jsonb_agg(jsonb_build_object('member_id', p.member_id, 'paid_minor', p.paid_minor)
        order by p.member_id)
      from public.expense_payers p where p.expense_id = e.id
    ),
    'splits', (
      select jsonb_agg(jsonb_build_object('member_id', s.member_id, 'owed_minor', s.owed_minor,
        'weight', s.weight) order by s.member_id)
      from public.expense_splits s where s.expense_id = e.id
    ),
    'items', (
      select coalesce(jsonb_agg(jsonb_build_object('label', i.label, 'amount_minor', i.amount_minor,
        'member_ids', (
          select jsonb_agg(im.member_id order by im.member_id) from public.expense_item_members im
          where im.expense_id = i.expense_id and im.position = i.position
        )) order by i.position), '[]')
      from public.expense_items i where i.expense_id = e.id
    )
  )
  from public.expenses e where e.id = p_expense_id
$$;

-- What a payload would store. Only for one that json_is_expense has accepted.
create function private.payload_content(p jsonb) returns jsonb
language sql immutable set search_path = ''
as $$
  select jsonb_build_object(
    'description', btrim(p ->> 'description'), 'total_minor', p -> 'total_minor', 'currency', p -> 'currency',
    'split_method', p -> 'split_method', 'expense_date', p -> 'expense_date',
    'payers', (
      select jsonb_agg(payer order by (payer ->> 'member_id')::uuid)
      from jsonb_array_elements(p -> 'payers') as payer
    ),
    'splits', (
      select jsonb_agg(split order by (split ->> 'member_id')::uuid)
      from jsonb_array_elements(p -> 'splits') as split
    ),
    'items', (
      select coalesce(jsonb_agg(jsonb_build_object('label', btrim(item ->> 'label'),
        'amount_minor', item -> 'amount_minor', 'member_ids', (
          select jsonb_agg(id order by id::uuid) from jsonb_array_elements_text(item -> 'member_ids') as id
        )) order by n), '[]')
      from jsonb_array_elements(p -> 'items') with ordinality as items (item, n)
    )
  )
$$;

-- Whether somebody who paid or has a split in this content has left the group.
create function private.has_left_member(p_content jsonb) returns boolean
language sql stable set search_path = ''
as $$
  select exists (
    select from jsonb_array_elements((p_content -> 'payers') || (p_content -> 'splits')) as person
    join public.group_members m on m.id = (person ->> 'member_id')::uuid
    where m.deleted_at is not null
  )
$$;

-- save_expense. ---------------------------------------------------------------------------------------

create function private.save_expense(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_answer jsonb := private.begin_write(p_op_id, p_device_id, p_device_seq, p);
  v_id uuid;
  v_group public.groups;
  v_old public.expenses;
  v_delete boolean := coalesce(p -> 'deleted' = 'true', false);
  v_stored jsonb;
  v_new jsonb;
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
  select * into v_old from public.expenses where id = v_id and group_id = v_group.id;
  if not private.accept_counter(p_device_id, v_id, p_device_seq) then
    return private.finish_write(p_op_id, 'stale', v_old.rev);
  end if;

  -- A new expense of an app has a random id: version 4. The server can make expenses with other ids, and everybody can
  -- change those. Nobody can use the id of an expense in another group.
  if v_old.id is null and (
    uuid_extract_version(v_id) is distinct from 4 or exists (select from public.expenses where id = v_id)
  ) then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;
  if v_old.deleted_at is not null then
    return private.finish_write(p_op_id, 'gone', v_old.rev);
  end if;

  v_stored := private.expense_content(v_id);
  if v_delete and v_old.id is not null then
    if private.has_left_member(v_stored) then
      raise sqlstate 'PT409' using message = 'member_left';
    end if;
    v_rev := private.next_rev(v_group.id);
    update public.expenses set deleted_at = now(), updated_by = v_user, updated_at = now(), rev = v_rev
    where id = v_id;
    return private.finish_write(p_op_id, 'ok', v_rev);
  end if;

  -- A missing key means unchanged, so the checks look at the expense as it will be. Only the items of an old
  -- method go away by themselves.
  -- All checks come before the expense is written, so a refused request writes no parts.
  v_new := coalesce(v_stored, '{}') || p;
  if not p ? 'items' and v_new -> 'split_method' <> '"itemized"' then
    v_new := v_new || '{"items": []}';
  end if;
  if not private.json_is_expense(v_new) then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;
  v_new := private.payload_content(v_new);
  if v_new ->> 'currency' <> v_group.default_currency and not v_delete then
    raise sqlstate 'PT409' using message = 'currency_mismatch';
  end if;
  if exists (
    select from jsonb_array_elements((v_new -> 'payers') || (v_new -> 'splits')) as person
    where not exists (
      select from public.group_members where id = (person ->> 'member_id')::uuid and group_id = v_group.id
    )
  ) then
    raise sqlstate 'PT404' using message = 'member_not_found';
  end if;
  -- Nothing may change the balance of somebody who left, nor who owes whom in an expense with them.
  if not v_delete and (private.has_left_member(v_stored) or private.has_left_member(v_new))
    and v_new - array['description', 'expense_date'] is distinct from v_stored - array['description', 'expense_date']
  then
    raise sqlstate 'PT409' using message = 'member_left';
  end if;
  if (v_new -> 'total_minor')::numeric <> private.json_sum(v_new -> 'payers', 'paid_minor')
    or (v_new -> 'total_minor')::numeric <> private.json_sum(v_new -> 'splits', 'owed_minor')
  then
    raise sqlstate 'PT422' using message = 'sums_do_not_match';
  end if;
  -- The size of the whole expense and not of p: also a small change writes all parts again.
  perform private.count_extra_writes(pg_column_size(v_new) / 4096);

  v_rev := private.next_rev(v_group.id);
  insert into public.expenses as e (id, group_id, description, total_minor, currency, split_method, expense_date,
    created_by, updated_by, rev, deleted_at)
  values (v_id, v_group.id, v_new ->> 'description', (v_new -> 'total_minor')::bigint,
    v_new ->> 'currency', v_new ->> 'split_method', (v_new ->> 'expense_date')::date, v_user, v_user, v_rev,
    case when v_delete then now() end)
  on conflict (id) do update
    set description = excluded.description, total_minor = excluded.total_minor, currency = excluded.currency,
      split_method = excluded.split_method, expense_date = excluded.expense_date,
      updated_by = excluded.updated_by, updated_at = now(), rev = excluded.rev
    where e.group_id = excluded.group_id;
  -- Somebody has just used this id in another group.
  if not found then
    raise sqlstate 'PT422' using message = 'invalid_payload';
  end if;

  delete from public.expense_item_members where expense_id = v_id;
  delete from public.expense_items where expense_id = v_id;
  delete from public.expense_payers where expense_id = v_id;
  delete from public.expense_splits where expense_id = v_id;
  insert into public.expense_payers (expense_id, group_id, member_id, paid_minor)
  select v_id, v_group.id, (payer ->> 'member_id')::uuid, (payer -> 'paid_minor')::bigint
  from jsonb_array_elements(v_new -> 'payers') as payer;
  insert into public.expense_splits (expense_id, group_id, member_id, owed_minor, weight)
  select v_id, v_group.id, (split ->> 'member_id')::uuid, (split -> 'owed_minor')::bigint,
    (split ->> 'weight')::numeric
  from jsonb_array_elements(v_new -> 'splits') as split;
  insert into public.expense_items (expense_id, group_id, position, label, amount_minor)
  select v_id, v_group.id, n, item ->> 'label', (item -> 'amount_minor')::bigint
  from jsonb_array_elements(v_new -> 'items') with ordinality as items (item, n);
  insert into public.expense_item_members (expense_id, group_id, position, member_id)
  select v_id, v_group.id, n, member_id::uuid
  from jsonb_array_elements(v_new -> 'items') with ordinality as items (item, n)
  cross join lateral jsonb_array_elements_text(item -> 'member_ids') as member_id;
  return private.finish_write(p_op_id, 'ok', v_rev);
end
$$;

create function api.save_expense(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb)
returns jsonb
language sql security invoker set search_path = ''
as $$ select private.save_expense(p_op_id, p_device_id, p_device_seq, p) $$;

grant execute on function
  api.save_expense(uuid, uuid, bigint, jsonb), private.save_expense(uuid, uuid, bigint, jsonb)
  to authenticated;
