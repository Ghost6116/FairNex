# Data model

Twenty tables in the schema `public`: fourteen for the user app and six for admin work and support.
A few more in the schema `private` hold what no app may see.

This is the target of Phase 1. The tables arrive with the branches in
[phase-1-core.md](phases/phase-1-core.md); tables and columns of later phases are marked. Unused columns
are not created early: adding a nullable one later is easy.

The exact columns, checks and functions of Phase 1 are in [SYNC_CONTRACT.md](SYNC_CONTRACT.md).

## Conventions
- `id uuid primary key`. The app makes the id, so rows can be created offline. How ids are built:
  [SYNC_CONTRACT.md](SYNC_CONTRACT.md), section 6. The server makes the ids of friendships, hidden groups
  and log rows.
- `created_at` and `updated_at` are `timestamptz not null`, set by the server and only for display. Logs have no
  `updated_at`.
- `rev bigint` on groups, group_members, expenses, settlements, comments and activity_log: the number that the
  group had after the last change of the row. Sync uses nothing else as a cursor.
- `deleted_at timestamptz` (soft delete) on rows that can be deleted. Settlements and logs are only ever
  added to and have none.
- The payers, splits, items and item members of an expense are replaced together with it. They have no
  `rev`, `created_at`, `updated_at` or `deleted_at` of their own.
- `group_id` is on every table that belongs to a group, also on those child tables. Foreign keys over
  `(expense_id, group_id)` and `(member_id, group_id)` make it impossible to put a member of another
  group into an expense.
- Amount columns end in `_minor` and are `bigint` minor units (cents, paise). Every `_minor` column has a
  check that keeps it between -9007199254740991 and 9007199254740991, the limit of `Money`: apps cannot
  load anything larger. An expense or a payment is at least 1 and at most 10^12, and no part of it is
  larger. So the balances of a group stay inside that limit up to 9,007 entries of the largest size. Beyond it the
  server still counts exactly (`numeric`), and the app shows no balance for this group
  ([SYNC_CONTRACT.md](SYNC_CONTRACT.md), section 6).
- Currency columns are `char(3)` ISO 4217 codes that the server knows.

## Who may do what
- Apps reach only the functions in the schema `api`, for reading and for writing. The API shows no table
  ([decision 0004](decisions/0004-sync-and-write-path.md)).
- Behind that, every table has a select policy with Row Level Security, and nobody has a right to insert, update or
  delete. The functions that read run with the rights of the caller, so "who can read" below counts for them.
- "Members" means people with an active row in `group_members`, in a group that is not deleted, whose account
  is active. The helper `private.is_group_member(group_id)` checks all three. A token stays valid for a while
  after an account was disabled or deleted, so the row alone is not enough. Policies use the list behind it,
  `private.my_group_ids()`, because that runs once per query and not once per row.
- `anon` and `service_role` have no rights on any table of the user app.

## User app tables

| Table | Columns | Who can read |
| --- | --- | --- |
| profiles | id (= the id in Supabase Auth), display_name (1–50 chars, null until set), avatar_path, default_currency (null until set), locale (the language for texts from the server, null: not chosen; every device keeps its own choice), status (active, disabled, deleted), last_seen_at (empty until Phase 4) | own row only |
| friendships | user_id (who asked), friend_id (null until accepted), invited_email (removed when accepted or withdrawn), status (pending, accepted), direct_group_id, deleted_at; one active row per pair | the person who asked; both once accepted |
| groups | name (1–80 chars, null for direct), type (trip, home, couple, other, direct), default_currency, simplify_debts, created_by, rev, deleted_at. Phase 2: cover_path | members |
| group_members | group_id, user_id (nullable), placeholder_name (nullable), left_name (nullable), role (owner, member), joined_at, rev, deleted_at (set when they left); exactly one of user_id and placeholder_name is set | members |
| expenses | group_id, description (1–200 chars), total_minor, currency, split_method (equal, exact, percent, shares, adjustment, itemized), expense_date, created_by, updated_by, rev, deleted_at. Phase 2: category, notes, receipt_path, recurrence_rule. Phase 3: fx_rate (to group currency, null if same) | members |
| expense_payers | expense_id, group_id, member_id, paid_minor (>= 0); primary key (expense_id, member_id) | members |
| expense_splits | expense_id, group_id, member_id, owed_minor (>= 0), weight; primary key (expense_id, member_id) | members |
| expense_items | expense_id, group_id, position, label, amount_minor (> 0) (for itemized receipts); primary key (expense_id, position) | members |
| expense_item_members | expense_id, group_id, position, member_id; primary key (expense_id, position, member_id) | members |
| settlements | group_id, from_member, to_member, amount_minor, currency, method (cash, upi, bank, paypal, other), note, settled_on (a date), reverses_id (the payment this row undoes; unique), created_by, rev. Phase 3: fx_rate | members |
| comments | expense_id, group_id, author_id, body (1–2000 chars), rev, deleted_at. Written from Phase 2 on | members |
| activity_log | id (a rising number), group_id, actor_id, action (created, updated, deleted, undone), entity_type (group, member, expense, settlement), entity_id, rev. Written by triggers; holds no amounts and no text | members |
| fx_rates (Phase 3) | base, quote, rate numeric(18,8), rate_date; primary key (base, quote, rate_date) | every signed-in user; only the scheduled function writes |
| device_tokens (Phase 2) | user_id, token (unique), platform (android, ios, web), last_seen_at | own rows |

- `weight` is what the person typed: basis points for percent, a whole number for shares, minor units for
  adjustment, otherwise null. The stored `owed_minor` is final. It is never calculated again on reading.
- Friend-to-friend expenses live in a hidden group of type `direct` between the two people, so every
  expense has a group and one set of rules covers both cases. The server creates it when a friend request
  is accepted, exactly one per pair. It closes when the friendship ends, which needs a balance of 0, and
  opens again with its history when the two become friends again.

### Names, pictures and email addresses
- The email address is not in `profiles`. It stays in Supabase Auth, and the app reads its own from the
  session. Row Level Security protects rows, not columns, so a copy could leak to other members.
- Other people get only a name and a picture, from functions that check who asks: for members of the same
  group, accepted friends, and people who sent a friend request.
- Accepting a friend request confirms the address: the person who typed it now knows whose it is. Nothing else
  does.
- Someone who left a group stays in its old expenses with the name of that day (`left_name`). It is
  cleared when they come back or delete their account. Later names and pictures are not shown there.

### Private tables
The API does not show the schema `private` either, and no app role has a right on its tables.

| Table | Holds |
| --- | --- |
| client_ops | the answer to every write, by user and operation id, so a repeated request gets the same one. Kept for 90 days, like the next two |
| device_counters | the last counter per user, device and row, to recognise requests that arrive late |
| daily_writes | writes, new friend requests and friends added to groups per user and day, for the daily limits. A large expense, a new name or an uploaded picture counts as several writes |
| sync_state | the `epoch` number, raised after a backup is restored |
| currencies | the ISO 4217 codes the server accepts: the same 155 as in expense_core |
| removed_groups | the ids of groups that were deleted for good, and nothing else. An old change from a phone that was offline for months cannot make them again |
| declined_friend_requests | who declined whom. The person who asked sees no difference, and later requests from them are not shown either |

### Pictures and deleted rows
- Profile pictures are files in the private bucket `avatars`, at most three per person; `avatar_path` names the one in
  use. Files are never deleted with SQL, only through the storage service.
- A row with `deleted_at` is not kept for ever. Nightly jobs delete, for good and in small steps: a group with
  everything in it 90 days after it was deleted, or at once when only deleted accounts are left in it; friendships of
  deleted accounts; friend requests after 90 days; accounts that never confirmed their address after 30 days. Profiles
  stay, without anything personal. The exact rules: [SYNC_CONTRACT.md](SYNC_CONTRACT.md), section 3, "What is deleted
  for good".

### Invariants
- Sum of `expense_payers.paid_minor` = `expenses.total_minor`.
- Sum of `expense_splits.owed_minor` = `expenses.total_minor`.
- Enforce both with a deferred constraint trigger checked at commit, and again in expense_core.
- A member with a non-zero balance cannot leave a group or be removed from it, and nothing may change
  the balance of someone who left. So the amounts of an expense with them are fixed, and it cannot be deleted,
  until they are added again.
- A group has at most 100 active people, and at most 500 rows in group_members with those who left.
- A person can make a new group only while they have fewer than 500 groups, and be added by a friend only while they
  have fewer than 400. Hidden and deleted groups do not count.
- A group has at most one owner, and only an active person with an account. When nobody can take over from an
  owner who leaves, the group is deleted.
- An expense or payment has the currency of its group until Phase 3. The group's currency can change only
  while the group has no payment and no expense, except deleted ones.
- A payment can be undone once. An undo cannot be undone.

## Admin and support tables (Phase 4)

| Table | Columns | Access |
| --- | --- | --- |
| admin_users | user_id (primary key), role (super_admin, support, viewer), created_by | no client access; read by `admin-*` functions |
| admin_audit_log | admin_id, action, target_type, target_id, reason, metadata jsonb (no personal data). Insert-only | super_admin reads through `admin-audit` |
| reports | reporter_id, target_type (group, comment, expense_note, profile), target_id, reason, snapshot (copy of the reported text), status (open, actioned, dismissed), handled_by, handled_at | reporter creates; support and super_admin read through functions |
| announcements | title, body, audience (all, android, ios, web), starts_at, ends_at, created_by | everyone reads active ones; support and super_admin write through functions |
| app_config (Phase 2) | key (primary key), value jsonb, updated_by. Keys: min_app_version; from Phase 4 also maintenance_mode and feature flags | everyone reads; super_admin writes through a function |
| support_messages | user_id, subject, body, status (open, answered, closed), handled_by | own rows; support and super_admin through functions |

## Admin views (aggregates only)
- `admin_v_daily_activity`: date, new_users, active_users, expenses_created, settlements_created.
- `admin_v_users`: id, email (from Supabase Auth), status, created_at, last_seen_at, group_count,
  expense_count.
- `admin_v_usage`: database size, storage bytes, function calls (for the cost monitor).
- `admin_v_health`: last FX fetch, failed syncs, outbox backlog reported by clients.

No admin view exposes expense amounts, descriptions, notes, receipts or comments. Reported content
reaches admins only as the `reports.snapshot` copy.
