-- Comments and the activity log. No screen shows them before phase 2, but the history starts now, so the first
-- feed is not empty. Exact rules: docs/SYNC_CONTRACT.md, section 2.

-- Comments. Nothing writes them yet. ------------------------------------------------------------------

create table public.comments (
  id uuid primary key,
  expense_id uuid not null,
  group_id uuid not null,
  author_id uuid not null references public.profiles (id),
  body text not null check (char_length(body) between 1 and 2000),
  rev bigint not null, -- the number of the group after the change, as in every row that is synced
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  foreign key (expense_id, group_id) references public.expenses (id, group_id)
);
alter table public.comments enable row level security;
create policy "comments in my groups" on public.comments for select to authenticated
  using (group_id = any (array(select private.my_group_ids())));
grant select on public.comments to authenticated;

-- The activity log. -----------------------------------------------------------------------------------

-- Who changed what, and when. No amounts and no text on purpose: they would stay here after somebody has changed
-- or deleted them. Rows are only ever added.
create table public.activity_log (
  id bigint generated always as identity primary key,
  group_id uuid not null references public.groups (id),
  actor_id uuid references public.profiles (id), -- null for the system, for example when an account is deleted
  action text not null check (action in ('created', 'updated', 'deleted', 'undone')),
  entity_type text not null check (entity_type in ('group', 'member', 'expense', 'settlement')),
  entity_id uuid not null,
  rev bigint not null, -- the number that the group has after the change
  created_at timestamptz not null default now()
);
create index on public.activity_log (group_id, id);
alter table public.activity_log enable row level security;
create policy "activity in my groups" on public.activity_log for select to authenticated
  using (group_id = any (array(select private.my_group_ids())));
grant select on public.activity_log to authenticated;

-- Adds one row. Its arguments: the action, the kind of thing, and the columns with the id of the group and of the
-- thing. The number comes from the changed row: every function raises it before or together with the change. What
-- counts as a change is in the conditions of the triggers.
create function private.log_activity() returns trigger
language plpgsql set search_path = ''
as $$
declare
  v_row jsonb := to_jsonb(new);
begin
  insert into public.activity_log (group_id, actor_id, action, entity_type, entity_id, rev)
  values ((v_row ->> tg_argv[2])::uuid, auth.uid(), tg_argv[0], tg_argv[1], (v_row ->> tg_argv[3])::uuid,
    (v_row ->> 'rev')::bigint);
  return null;
end
$$;

-- Groups. The hidden group of two friends is no news. A change of rev alone is something else in the group.
create trigger activity_created after insert on public.groups
  for each row when (new.type <> 'direct')
  execute function private.log_activity('created', 'group', 'id', 'id');
create trigger activity_updated after update on public.groups
  for each row when (new.type <> 'direct'
    and (new.name, new.type, new.default_currency, new.simplify_debts)
      is distinct from (old.name, old.type, old.default_currency, old.simplify_debts))
  execute function private.log_activity('updated', 'group', 'id', 'id');
create trigger activity_deleted after update on public.groups
  for each row when (new.type <> 'direct' and old.deleted_at is null and new.deleted_at is not null)
  execute function private.log_activity('deleted', 'group', 'id', 'id');

-- Members. The first ones come with their group and have the number 1. So the two friends of a hidden group never
-- get here: nobody else is added to it, and nobody leaves it.
create trigger activity_created after insert on public.group_members
  for each row when (new.rev > 1)
  execute function private.log_activity('created', 'member', 'group_id', 'id');
create trigger activity_returned after update on public.group_members
  for each row when (old.deleted_at is not null and new.deleted_at is null)
  execute function private.log_activity('created', 'member', 'group_id', 'id');
create trigger activity_updated after update on public.group_members
  for each row when (old.deleted_at is null and new.placeholder_name <> old.placeholder_name)
  execute function private.log_activity('updated', 'member', 'group_id', 'id');
create trigger activity_deleted after update on public.group_members
  for each row when (old.deleted_at is null and new.deleted_at is not null)
  execute function private.log_activity('deleted', 'member', 'group_id', 'id');

-- Expenses. Only save_expense changes them, and never a deleted one. So every update is an edit, also one of the
-- shares alone, or the deletion. The parts have no trigger: they are written again with every save.
create trigger activity_created after insert on public.expenses
  for each row when (new.deleted_at is null)
  execute function private.log_activity('created', 'expense', 'group_id', 'id');
create trigger activity_updated after update on public.expenses
  for each row when (new.deleted_at is null)
  execute function private.log_activity('updated', 'expense', 'group_id', 'id');
create trigger activity_deleted after update on public.expenses
  for each row when (new.deleted_at is not null)
  execute function private.log_activity('deleted', 'expense', 'group_id', 'id');

-- Payments. An undo is news about the payment that was undone.
create trigger activity_created after insert on public.settlements
  for each row when (new.reverses_id is null)
  execute function private.log_activity('created', 'settlement', 'group_id', 'id');
create trigger activity_undone after insert on public.settlements
  for each row when (new.reverses_id is not null)
  execute function private.log_activity('undone', 'settlement', 'group_id', 'reverses_id');
