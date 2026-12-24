-- Expenses with their parts, payments, the balance, and reading all of it. The functions that write follow in the
-- next two files. Exact rules: docs/SYNC_CONTRACT.md.

-- Expenses. -------------------------------------------------------------------------------------------

create table public.expenses (
  id uuid primary key,
  group_id uuid not null references public.groups (id),
  description text not null check (private.is_line(description, 200)),
  total_minor bigint not null check (total_minor between 1 and 1000000000000),
  -- That of the group. Only a deleted expense may have another one.
  currency char(3) not null references private.currencies (code),
  split_method text not null
    check (split_method in ('equal', 'exact', 'percent', 'shares', 'adjustment', 'itemized')),
  expense_date date not null check (expense_date between '1900-01-01' and '2199-12-31'),
  created_by uuid not null references public.profiles (id),
  updated_by uuid not null references public.profiles (id),
  rev bigint not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (id, group_id) -- for the foreign keys of the parts
);
create index on public.expenses (group_id, rev);
alter table public.expenses enable row level security;

-- The parts of an expense are deleted and written again with every save. The foreign keys include the group, so
-- that nobody from another group gets into an expense.

create table public.expense_payers (
  expense_id uuid not null,
  group_id uuid not null,
  member_id uuid not null,
  paid_minor bigint not null check (paid_minor between 0 and 1000000000000),
  primary key (expense_id, member_id),
  foreign key (expense_id, group_id) references public.expenses (id, group_id),
  foreign key (member_id, group_id) references public.group_members (id, group_id)
);
alter table public.expense_payers enable row level security;

create table public.expense_splits (
  expense_id uuid not null,
  group_id uuid not null,
  member_id uuid not null,
  owed_minor bigint not null check (owed_minor between 0 and 1000000000000), -- final, never calculated again
  -- What the person typed: basis points, shares or an adjustment in minor units. Null for the other methods.
  weight bigint check (weight between -1000000000000 and 1000000000000),
  primary key (expense_id, member_id),
  foreign key (expense_id, group_id) references public.expenses (id, group_id),
  foreign key (member_id, group_id) references public.group_members (id, group_id)
);
alter table public.expense_splits enable row level security;

create table public.expense_items (
  expense_id uuid not null,
  group_id uuid not null,
  position int not null check (position between 1 and 100),
  label text not null check (private.is_line(label, 100)),
  amount_minor bigint not null check (amount_minor between 1 and 1000000000000),
  primary key (expense_id, position),
  foreign key (expense_id, group_id) references public.expenses (id, group_id)
);
alter table public.expense_items enable row level security;

create table public.expense_item_members (
  expense_id uuid not null,
  group_id uuid not null,
  position int not null,
  member_id uuid not null,
  primary key (expense_id, position, member_id),
  foreign key (expense_id, group_id) references public.expenses (id, group_id),
  foreign key (expense_id, position) references public.expense_items (expense_id, position),
  foreign key (member_id, group_id) references public.group_members (id, group_id)
);
alter table public.expense_item_members enable row level security;

-- The sums. -------------------------------------------------------------------------------------------

-- Whether what was paid and what is owed both add up to the total.
create function private.expense_adds_up(p_expense_id uuid) returns boolean
language sql stable set search_path = ''
as $$
  select total_minor is not distinct from
      (select sum(paid_minor) from public.expense_payers where expense_id = p_expense_id)
    and total_minor is not distinct from
      (select sum(owed_minor) from public.expense_splits where expense_id = p_expense_id)
  from public.expenses where id = p_expense_id
$$;

-- The safety net for every function that writes expenses. It looks at the end of the transaction, when all parts
-- are there. By then the role is that of the app again, so without "security definer" the policies could hide
-- rows from the sums.
create function private.check_expense_sums() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  v_ids uuid[];
begin
  if tg_table_name = 'expenses' then
    v_ids := array[new.id];
  else
    v_ids := array[old.expense_id, new.expense_id];
  end if;
  if exists (select from unnest(v_ids) as id where not private.expense_adds_up(id)) then
    raise check_violation using message = 'the parts of an expense do not add up to its total';
  end if;
  return null;
end
$$;
create constraint trigger expense_sums after insert or update of total_minor on public.expenses
  deferrable initially deferred for each row execute function private.check_expense_sums();
create constraint trigger expense_sums after insert or update or delete on public.expense_payers
  deferrable initially deferred for each row execute function private.check_expense_sums();
create constraint trigger expense_sums after insert or update or delete on public.expense_splits
  deferrable initially deferred for each row execute function private.check_expense_sums();

-- Payments. -------------------------------------------------------------------------------------------

-- Rows are only ever added. A wrong payment is undone by a second row in the other direction.
create table public.settlements (
  id uuid primary key,
  group_id uuid not null references public.groups (id),
  from_member uuid not null,
  to_member uuid not null,
  amount_minor bigint not null check (amount_minor between 1 and 1000000000000),
  currency char(3) not null references private.currencies (code),
  method text not null check (method in ('cash', 'upi', 'bank', 'paypal', 'other')),
  note text check (private.is_line(note, 200)),
  settled_on date not null check (settled_on between '1900-01-01' and '2199-12-31'),
  reverses_id uuid unique, -- the payment that this row undoes, at most once
  created_by uuid not null references public.profiles (id),
  rev bigint not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, group_id), -- for the foreign key below
  foreign key (from_member, group_id) references public.group_members (id, group_id),
  foreign key (to_member, group_id) references public.group_members (id, group_id),
  foreign key (reverses_id, group_id) references public.settlements (id, group_id),
  check (from_member <> to_member)
);
create index on public.settlements (group_id, rev);
alter table public.settlements enable row level security;

-- Who may read. ---------------------------------------------------------------------------------------

create policy "expenses of my groups" on public.expenses for select to authenticated
  using (group_id = any (array(select private.my_group_ids())));
create policy "payers in my groups" on public.expense_payers for select to authenticated
  using (group_id = any (array(select private.my_group_ids())));
create policy "splits in my groups" on public.expense_splits for select to authenticated
  using (group_id = any (array(select private.my_group_ids())));
create policy "items in my groups" on public.expense_items for select to authenticated
  using (group_id = any (array(select private.my_group_ids())));
create policy "people of items in my groups" on public.expense_item_members for select to authenticated
  using (group_id = any (array(select private.my_group_ids())));
create policy "payments in my groups" on public.settlements for select to authenticated
  using (group_id = any (array(select private.my_group_ids())));
grant select on
  public.expenses, public.expense_payers, public.expense_splits, public.expense_items,
  public.expense_item_members, public.settlements
  to authenticated;

-- The balance. ----------------------------------------------------------------------------------------

-- The net of every member, also of those who left: above 0 the group owes them, below 0 they owe the group. The
-- rule is that of docs/MONEY_LOGIC.md: paid - owed + payments made - payments received. Deleted expenses do not
-- count. A payment and its undo both count, so together they are zero.
create function private.group_nets(p_group_id uuid) returns table (member_id uuid, net_minor numeric)
language sql stable set search_path = ''
as $$
  select m.id, coalesce(sum(entry.amount), 0)
  from public.group_members m
  left join (
    select p.member_id, p.paid_minor as amount
    from public.expenses e join public.expense_payers p on p.expense_id = e.id
    where e.group_id = p_group_id and e.deleted_at is null
    union all
    select s.member_id, -s.owed_minor
    from public.expenses e join public.expense_splits s on s.expense_id = e.id
    where e.group_id = p_group_id and e.deleted_at is null
    union all
    select from_member, amount_minor from public.settlements where group_id = p_group_id
    union all
    select to_member, -amount_minor from public.settlements where group_id = p_group_id
  ) as entry on entry.member_id = m.id
  where m.group_id = p_group_id
  group by m.id
$$;

-- The currency of a group. ----------------------------------------------------------------------------

-- Expenses and payments have the currency of their group, so it can only change while there are none.
create function private.check_currency_change() returns trigger
language plpgsql set search_path = ''
as $$
begin
  if exists (select from public.expenses where group_id = new.id and deleted_at is null)
    or exists (select from public.settlements where group_id = new.id)
  then
    raise sqlstate 'PT409' using message = 'currency_locked';
  end if;
  return new;
end
$$;
create trigger currency_change before update of default_currency on public.groups
  for each row when (new.default_currency <> old.default_currency)
  execute function private.check_currency_change();

-- Reading a group: now with its expenses and payments. ------------------------------------------------

-- Null when the policy hides the group. The page is every expense and payment with a number above p_after, up to
-- the number of row p_limit. So all rows with one number are always on the same page. p_limit is never above 100,
-- because the whole answer is made in memory.
-- One answer has to be one moment, so every function in here is "stable".
create or replace function api.sync_group(p_group_id uuid, p_after bigint default 0, p_limit int default 100)
returns jsonb
language sql stable security invoker set search_path = ''
as $$
  select jsonb_build_object(
    'group', jsonb_build_object('id', g.id, 'name', g.name, 'type', g.type,
      'default_currency', g.default_currency, 'simplify_debts', g.simplify_debts, 'created_by', g.created_by,
      'created_at', g.created_at, 'updated_at', g.updated_at, 'rev', g.rev),
    'members', private.members_with_names(g.id),
    'expenses', (
      select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'description', e.description,
        'total_minor', e.total_minor, 'currency', e.currency, 'split_method', e.split_method,
        'expense_date', e.expense_date, 'created_by', e.created_by, 'updated_by', e.updated_by,
        'created_at', e.created_at, 'updated_at', e.updated_at, 'deleted_at', e.deleted_at, 'rev', e.rev,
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
          select coalesce(jsonb_agg(jsonb_build_object('position', i.position, 'label', i.label,
            'amount_minor', i.amount_minor, 'member_ids', (
              select jsonb_agg(im.member_id order by im.member_id)
              from public.expense_item_members im
              where im.expense_id = i.expense_id and im.position = i.position
            )) order by i.position), '[]')
          from public.expense_items i where i.expense_id = e.id
        )
      ) order by e.rev, e.id), '[]')
      from public.expenses e
      where e.group_id = g.id and e.rev > cursor.after and e.rev <= page.last_rev
    ),
    'settlements', (
      select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'from_member', s.from_member,
        'to_member', s.to_member, 'amount_minor', s.amount_minor, 'currency', s.currency, 'method', s.method,
        'note', s.note, 'settled_on', s.settled_on, 'reverses_id', s.reverses_id, 'created_by', s.created_by,
        'created_at', s.created_at, 'rev', s.rev) order by s.rev, s.id), '[]')
      from public.settlements s
      where s.group_id = g.id and s.rev > cursor.after and s.rev <= page.last_rev
    ),
    'next_after', case when rest.has_more then page.last_rev else g.rev end,
    'has_more', rest.has_more
  )
  from public.groups g
  cross join lateral (select greatest(coalesce(p_after, 0), 0) as after) as cursor
  -- Null when there is nothing new.
  cross join lateral (
    select max(rev) as last_rev from (
      select e.rev from public.expenses e where e.group_id = g.id and e.rev > cursor.after
      union all
      select s.rev from public.settlements s where s.group_id = g.id and s.rev > cursor.after
      order by rev
      limit least(greatest(coalesce(p_limit, 100), 1), 100)
    ) as numbers
  ) as page
  cross join lateral (
    select exists (select from public.expenses e where e.group_id = g.id and e.rev > page.last_rev)
      or exists (select from public.settlements s where s.group_id = g.id and s.rev > page.last_rev)
      as has_more
  ) as rest
  where g.id = p_group_id
$$;
