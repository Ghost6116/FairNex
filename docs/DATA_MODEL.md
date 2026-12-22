# Data model

Twenty tables: fourteen for the user app and six for admin work and support.

Conventions for every table unless noted:
- `id uuid primary key default gen_random_uuid()`
- `created_at timestamptz not null default now()`, `updated_at timestamptz not null default now()`
  (trigger keeps it current), `deleted_at timestamptz` for soft delete
- Amount columns end in `_minor` and are `bigint` minor units (cents, paise). Currency columns are
  `char(3)` ISO 4217 codes. Every `_minor` column has a check that keeps it between -9007199254740991
  and 9007199254740991, the limit of `Money`: apps cannot load anything larger.
- RLS enabled on every table. "Members" means rows in `group_members` with `user_id = auth.uid()`
  for the row's group, checked through a `security definer` helper `is_group_member(group_id)`.

## User app tables

| Table | Columns | Who can read / write |
| --- | --- | --- |
| profiles | id (= auth.users.id), display_name, email, avatar_path, default_currency, locale, status (active, disabled, deleted), last_seen_at | own row; display_name and avatar of people you share a group with |
| friendships | user_id, friend_id, status (pending, accepted); unique (user_id, friend_id); user_id <> friend_id | both people |
| groups | name (1–80 chars), type (trip, home, couple, other, direct), default_currency, simplify_debts, cover_path, created_by | members |
| group_members | group_id, user_id (nullable), placeholder_name (nullable), role (owner, member), joined_at; exactly one of user_id and placeholder_name is set | members |
| expenses | group_id, description, total_minor (> 0), currency, fx_rate (to group currency, null if same), category, expense_date, notes, receipt_path, recurrence_rule, created_by | members |
| expense_payers | expense_id, member_id, paid_minor (>= 0); primary key (expense_id, member_id) | members |
| expense_splits | expense_id, member_id, owed_minor, split_method (equal, exact, percent, shares, adjustment, itemized), weight | members |
| expense_items | expense_id, label, amount_minor (for itemized receipts) | members |
| expense_item_members | item_id, member_id | members |
| settlements | group_id, from_member, to_member, amount_minor (> 0), currency, fx_rate, method (cash, upi, bank, paypal, other), note, settled_at, created_by. Append-only: no update or delete policy; corrections are new rows | members |
| comments | expense_id, author_id, body (1–2000 chars) | members |
| activity_log | group_id, actor_id, action, entity_type, entity_id. Written by triggers | members (read only) |
| fx_rates | base, quote, rate numeric(18,8), rate_date; primary key (base, quote, rate_date). No soft delete | every signed-in user reads; only the scheduled function writes |
| device_tokens | user_id, token (unique), platform (android, ios, web), last_seen_at | own rows |

Friend-to-friend expenses live in a hidden group of type `direct` between the two people, so every
expense has a group and one set of rules covers both cases.

### Invariants
- Sum of `expense_payers.paid_minor` = `expenses.total_minor`.
- Sum of `expense_splits.owed_minor` = `expenses.total_minor`.
- Enforce both with a deferred constraint trigger checked at commit, and again in expense_core.
- A member with a non-zero balance cannot be removed from a group.

## Admin and support tables

| Table | Columns | Access |
| --- | --- | --- |
| admin_users | user_id (primary key), role (super_admin, support, viewer), created_by | no client access; read by `admin-*` functions |
| admin_audit_log | admin_id, action, target_type, target_id, reason, metadata jsonb (no personal data). Insert-only | super_admin reads through `admin-audit` |
| reports | reporter_id, target_type (group, comment, expense_note, profile), target_id, reason, snapshot (copy of the reported text), status (open, actioned, dismissed), handled_by, handled_at | reporter creates; support and super_admin read through functions |
| announcements | title, body, audience (all, android, ios, web), starts_at, ends_at, created_by | everyone reads active ones; support and super_admin write through functions |
| app_config | key (primary key), value jsonb, updated_by. Keys: min_app_version, maintenance_mode, feature flags | everyone reads; super_admin writes through a function |
| support_messages | user_id, subject, body, status (open, answered, closed), handled_by | own rows; support and super_admin through functions |

## Admin views (aggregates only)
- `admin_v_daily_activity`: date, new_users, active_users, expenses_created, settlements_created.
- `admin_v_users`: id, email, status, created_at, last_seen_at, group_count, expense_count.
- `admin_v_usage`: database size, storage bytes, function calls (for the cost monitor).
- `admin_v_health`: last FX fetch, failed syncs, outbox backlog reported by clients.

No admin view exposes expense amounts, descriptions, notes, receipts or comments. Reported content
reaches admins only as the `reports.snapshot` copy.
