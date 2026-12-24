# Sync contract: app and database, phase 1

The exact agreement between `apps/user_app` (`core/sync`) and `supabase/`. The database, the app and the
app's fake server are built from this file. Why it works this way, and the rules for the outbox and the
cursor: [decision 0004](decisions/0004-sync-and-write-path.md). The money rules:
[MONEY_LOGIC.md](MONEY_LOGIC.md).

A change here is a change of three things: the migration, the app and the fake server.

| Slice | Brings |
| --- | --- |
| 14 | currencies, `groups`, `group_members`, `save_group`, `save_group_member` (placeholders only), `sync_group`, the new parts of `sync_overview` and `save_profile` |
| 18 | expenses with payers, splits and items, `save_expense` |
| 23 | `settlements`, `add_settlement`, `remove_group_member`, `delete_group`, the rules for people who left |
| 24 | `comments`, `activity_log` |
| 26 | `friendships`, `request_friend`, `answer_friend_request`, `remove_friend`, real people in `save_group_member` |
| 28 | the live signal |
| 29 | profile pictures |

What happens when an account is deleted (end of section 3) grows with the tables: the role of the owner,
`left_name` and the new numbers in slice 14, friendships in 26, pictures and the daily cleaning in 29.

`sync_overview` and `sync_group` have their final form from slice 14 on. Lists whose table does not exist yet
are empty. Until slice 26, `save_group_member` answers `not_a_friend` for every real person who is not active in
the group already.

## 1. Basics

### Calls
- Every function is in the schema `api` and is called with `rpc()`. Only signed-in users may call them; everybody
  else gets 42501.
- The API shows nothing else. A function that does not exist is PGRST202 (status 404), a table PGRST205 (404), and
  another schema such as `public` PGRST106 (406).
- Every function that writes has the same four parameters and the same answer:

```
api.<name>(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb) returns jsonb
{"status": "ok" | "gone" | "stale", "rev": number | null}
```

- `p` is an object. A key that the function does not know is an error (`invalid_payload`). So a new key goes
  to the server first and to the apps later.
- A missing key means "unchanged". For a new row it means "not given", which is an error for a required key.
  `null` means "clear" and is allowed only where this file says so.

### Types in JSON

| Name here | JSON | Rule |
| --- | --- | --- |
| uuid | text | lower case, with hyphens |
| random id | uuid | version 4. The server checks it with `uuid_extract_version`, so nobody can take an id that section 6 builds with version 5. It checks this only for a new row: later the server itself makes some expenses, with version 5 ids, and everybody can edit those |
| amount | number | whole minor units, no fraction. An expense, an item and a payment: 1 to 10^12. `paid_minor` and `owed_minor`: 0 to 10^12 |
| code | text | one of the 155 currencies in section 2 |
| day | text | `YYYY-MM-DD`, a real date from 1900-01-01 to 2199-12-31. The day the person chose, without a time zone |
| time | text | ISO 8601 with time zone, from the server, only for display |
| line(n) | text | 1 to n characters after the spaces at both ends are cut off. No line breaks, no control characters, none of U+2028–202E and U+2066–2069 (the rule of `profiles.display_name`) |

- Characters are Unicode code points: `text.runes.length` in Dart, not `text.length`.
- The server cuts off normal spaces and refuses any other white space at the ends. The app first turns line breaks
  and tabs into spaces, drops the other forbidden characters and uses `trim()`. So a pasted text is never refused.
- The server compares numbers as `numeric` before it casts them, and never turns the whole payload into a text.
- It checks the form of a text before it casts it, with `[0-9]` and not with `\d`: `today` and `infinity` are dates
  for Postgres, and `\d` also matches the digits of other scripts. A wrong value is always `invalid_payload`, never
  an error of Postgres.

### Limits

| What | Limit | Error |
| --- | --- | --- |
| Payload | under 64 KB as stored `jsonb`. The app allows 50,000 bytes of JSON text, which always fits | `invalid_payload` |
| Writes per person and day (UTC) | 2,000. Repeated and refused requests do not count, large ones count as several | `daily_limit` |
| New friend requests per person and day (UTC) | 20 | `daily_limit` |
| Friends whom one person adds to groups per day (UTC) | 100. Counted for each group, also when somebody comes back. Placeholders and people who are in the group already do not count | `daily_limit` |
| Groups in which a person is active | 500 when they make a new one. Others can add them only up to 400, so nobody can use up all places of somebody else. Hidden and deleted groups do not count | `too_many_groups` |
| Active people per group, placeholders included | 100. People who left do not count | `group_full` |
| Rows in `group_members` per group | 500, people who left included. So `members` in section 4 has an end. Somebody who left can still come back | `group_full` |
| Payers, splits | 1 to 100 each, every person once | `invalid_payload` |
| Items per expense | 100 | `invalid_payload` |
| Pictures per person in storage | 3 | refused by storage |

The app checks the same limits in its forms, so `invalid_payload` never happens in normal use. A long receipt
shared by many people reaches the 50,000 bytes first: the form then asks to split it into two expenses.

Every request that writes counts as one write. Three things are as much work as many, and count as more:
- `save_expense` that stores a content: one more for every full 4,096 bytes of the whole expense as `jsonb`, also when
  only the description changes, because all parts are written again. An expense with 30 people counts as one, one with
  100 payers, splits and items as 11. Deleting a stored expense counts as one.
- `save_profile` with a new name or picture: one more for every group in which the person is active, but never more
  than 200 more.
- A profile picture that is uploaded: 20, so at most 100 a day. The storage service refuses more with the status 403 and
  the message `daily_limit`.

The app does not calculate this: after `daily_limit` it tries again later, as always. The fake server may take the
length of the JSON text for the size.

## 2. Tables

- All `id` columns are `uuid primary key` unless noted. All tables have `created_at` and `updated_at`, except: the
  parts of an expense have neither, `activity_log` has only `created_at`, `currencies` has only its code.
- "Members" can read means: people with an active row in the group, while the group is not deleted **and their
  account is active**. `private.is_group_member` checks all three. The account matters: a token stays valid for up
  to an hour after an account was disabled or deleted, and somebody who deleted the account keeps an active row
  (end of section 3). Policies compare with `private.my_group_ids()`, the same rule: a query then asks once and
  not for every row.
- Nobody can write directly, and the API does not show the tables (section 1).
- Columns that hold a user point to `profiles(id)`, whose rows are never deleted.
- Foreign keys to expenses, members and payments always include `group_id`, for example
  `(from_member, group_id)`. So nothing can point into another group.

**groups** (members)

| Column | Type | Rule |
| --- | --- | --- |
| name | text, null | line(80). Null exactly when the type is `direct` |
| type | text | `trip`, `home`, `couple`, `other`, `direct` |
| default_currency | char(3) | known currency |
| simplify_debts | boolean | default false |
| created_by | uuid | user |
| rev | bigint | the counter of the group, starts at 1 |
| updated_at | timestamptz | changes only with the four values above, not with every `rev` |
| deleted_at | timestamptz, null | a deleted group is invisible to everybody |

**group_members** (members) · unique `(id, group_id)` · unique `(group_id, user_id)` · index `(user_id)`

| Column | Type | Rule |
| --- | --- | --- |
| group_id | uuid | |
| user_id | uuid, null | a real person |
| placeholder_name | text, null | line(50). Exactly one of `user_id` and `placeholder_name` is set |
| left_name | text, null | only for a real person who left: the name of that day |
| role | text | `owner` or `member`. At most one owner per group; only an active real person; none in a `direct` group |
| joined_at | timestamptz | new when somebody comes back |
| rev | bigint | |
| deleted_at | timestamptz, null | set: left or was removed. "Active" means null |

**expenses** (members) · unique `(id, group_id)` · index `(group_id, rev)`

| Column | Type | Rule |
| --- | --- | --- |
| group_id | uuid | never changes |
| description | text | line(200) |
| total_minor | bigint | 1 to 10^12 |
| currency | char(3) | that of the group, unless the expense is deleted |
| split_method | text | `equal`, `exact`, `percent`, `shares`, `adjustment`, `itemized` |
| expense_date | date | day |
| created_by, updated_by | uuid | user, set by the server |
| rev | bigint | |
| deleted_at | timestamptz, null | final once set |

**The parts of an expense** (members). They are deleted and written again with every save.

| Table | Columns | Primary key |
| --- | --- | --- |
| expense_payers | expense_id, group_id, member_id, paid_minor bigint 0 to 10^12 | (expense_id, member_id) |
| expense_splits | expense_id, group_id, member_id, owed_minor bigint 0 to 10^12, weight bigint null | (expense_id, member_id) |
| expense_items | expense_id, group_id, position int (1, 2, 3 …), label line(100), amount_minor 1 to 10^12 | (expense_id, position) |
| expense_item_members | expense_id, group_id, position, member_id | (expense_id, position, member_id) |

A deferred constraint trigger checks both sums (section 6) at commit and raises 23514. It is only the safety net:
`save_expense` checks first. Its function is `security definer`, because it runs at commit with the role
`authenticated`, and Row Level Security could then hide rows from the sum.

**settlements** (members) · unique `(id, group_id)` · index `(group_id, rev)` · rows are only ever added

| Column | Type | Rule |
| --- | --- | --- |
| group_id | uuid | |
| from_member, to_member | uuid | two different members |
| amount_minor | bigint | 1 to 10^12 |
| currency | char(3) | that of the group |
| method | text | `cash`, `upi`, `bank`, `paypal`, `other` |
| note | text, null | line(200) |
| settled_on | date | day |
| reverses_id | uuid, null | unique; the payment that this row undoes |
| created_by | uuid | user, set by the server |
| rev | bigint | |

**comments** (members; no write function and not part of sync before phase 2): expense_id, group_id, author_id,
body (1 to 2,000 characters), rev, deleted_at.

**activity_log** (members; not part of sync in phase 1): `id bigint generated always as identity`, group_id,
actor_id (user, null for the system), action (`created`, `updated`, `deleted`, `undone`), entity_type (`group`,
`member`, `expense`, `settlement`), entity_id, rev. No amounts, no text. `rev` is the number that the group has after
the change; two rows of one change have the same. Triggers write one row per change:

| Change | Row |
| --- | --- |
| Group created, edited, deleted | group: `created`, `updated`, `deleted`. The first members of a new group get no row of their own |
| Member added or back, placeholder renamed, member left or removed | member: `created`, `updated`, `deleted` |
| Expense created, edited, deleted | expense: `created`, `updated`, `deleted`. Every save of a stored expense counts as an edit. A new expense that arrives already deleted: no row |
| Payment, undo | settlement: `created`; `undone` with the id of the payment that was undone |
| Only `rev`, a role or a person's own name changed | no row |
| Anything about a `direct` group or its two members | no row. Its expenses and payments are logged like all others |

**friendships** (the person who asked; once accepted both) · the server makes the id

| Column | Type | Rule |
| --- | --- | --- |
| user_id | uuid | who asked |
| friend_id | uuid, null | null until accepted; never the same as `user_id` |
| invited_email | text, null | lower case. Set only while the request is open |
| status | text | `pending`, `accepted` |
| direct_group_id | uuid, null | the hidden group, set when accepted |
| deleted_at | timestamptz, null | withdrawn or no longer friends. Nobody can read the row then |

Unique among rows that are not deleted: `(user_id, invited_email)`, and the pair of `user_id` and `friend_id` in
either order. The index for the pair needs `where friend_id is not null`: `least` and `greatest` skip a null, so
without it a person could have only one open request. Index `(invited_email)` for the incoming ones.

**profiles** (own row): as built in slice 6. New: `default_currency` points to the list of currencies.

**Private**, readable by no app: `client_ops`, `device_counters`, `sync_state` as built; `daily_writes` gets
`friend_requests` and `people_added`, both `int not null default 0`; `currencies` (`code char(3) primary key`); `declined_friend_requests`
(`user_id` who asked, `declined_by`; both together are the primary key); `removed_groups` (`id uuid primary key`, see
"What is deleted for good" in section 3).

**The 155 currencies** are those of `currencyExponents` in expense_core (ISO 4217, list of 2026-09-17). A Dart
test compares its list with the migration.

```
AED AFN ALL AMD AOA ARS AUD AWG AZN BAM BBD BDT BHD BIF BMD BND BOB BRL BSD BTN BWP BYN BZD CAD CDF CHF
CLP CNY COP CRC CUP CVE CZK DJF DKK DOP DZD EGP ERN ETB EUR FJD FKP GBP GEL GHS GIP GMD GNF GTQ GYD HKD
HNL HTG HUF IDR ILS INR IQD IRR ISK JMD JOD JPY KES KGS KHR KMF KPW KRW KWD KYD KZT LAK LBP LKR LRD LSL
LYD MAD MDL MGA MKD MMK MNT MOP MRU MUR MVR MWK MXN MYR MZN NAD NGN NIO NOK NPR NZD OMR PAB PEN PGK PHP
PKR PLN PYG QAR RON RSD RUB RWF SAR SBD SCR SDG SEK SGD SHP SLE SOS SRD SSP STN SVC SYP SZL THB TJS TMT
TND TOP TRY TTD TWD TZS UAH UGX USD UYU UZS VED VES VND VUV WST XAF XCD XCG XOF XPF YER ZAR ZMW ZWG
```

## 3. Writing

### The steps of every write function
The first step that fails decides the answer.

1. `begin_write`: signed in, account active, payload is an object under 64 KB, ids and counter of the request
   are there. A known operation id gets its stored answer here. Then the daily limit.
2. The ids that name the group and the row are there and are uuids (`invalid_payload`).
3. Lock the group. Then, **in a statement of its own**, check that the caller is an active member, otherwise
   `not_a_member`. In the statement that waits for the lock, Postgres still sees a member who was removed
   meanwhile. The answer is the same for a group that does not exist, one that is deleted and one of other people.
   A function without a group locks what it names, for example the friendship. Only "Decline" locks nothing (see
   `answer_friend_request`).
4. `accept_counter` with the id in the column "Counter" below. Lower than the last one: `stale`.
5. The checks of the function, in the order listed there.
6. Save. `groups.rev` rises by exactly 1, and every row that was touched gets the new number. Answer `ok`.

- An error undoes everything, also the counter, the operation id and the count of the day. The same request can
  be sent again as it is.
- `rev` in the answer is the number of the row now, also for `gone` and `stale`. For a group it is `groups.rev`.
  `save_profile` and the three functions for friends always answer null.
- `gone`, `stale` and a repeated request never change `rev`.
- Locks are always taken in this order: own profile, the pair of people (an advisory lock, only for "Accept"),
  friendships by id, groups by id. What was read before a lock is read again after it. No function locks the profile
  of somebody else.
- Two functions lock friendships that they do not change. `save_group_member` locks the one with a real person: so it
  cannot end, and the friend cannot delete their account, in the middle of being added. `save_profile` with a new name
  or picture locks all own ones before it looks for the groups: otherwise a group to which a friend is just adding
  this person would keep the old one.

| Function | Counter | Used | Who |
| --- | --- | --- | --- |
| `save_profile` | own user id | outbox | oneself |
| `save_group` | group id | outbox; a new currency online only | any member; anyone for a new group |
| `save_group_member` | member id | outbox | any member |
| `save_expense` | expense id | outbox | any member |
| `add_settlement` | payment id | outbox | any member, also for two other people |
| `remove_group_member` | member id | online only | oneself (leave); the owner for others |
| `delete_group` | group id | online only | the owner |
| `request_friend` | none | online only | anyone |
| `answer_friend_request` | friendship id | online only | the person who was asked |
| `remove_friend` | friendship id | online only | the person who asked; once accepted both |

"Online only": the app first does a complete run (section 7), so that everything is sent and the balances on the
screen are current. If something could not be sent, the action does not start. Rejected changes do not stop it,
except for leaving and removing (section 6). Then the app calls the function directly and changes nothing on the
device itself. Without an answer it may repeat the call with the same operation id and counter. The next run
follows at once and brings the result. `stale` means "not done" here: ask the person to try again. The
app raises its counter first, and takes a new device id after the second time in a row, so the next try works.

### Errors

| SQLSTATE | Key | Meaning |
| --- | --- | --- |
| PT401 | `not_signed_in` | the token has no user |
| PT403 | `account_disabled` | the account is disabled or deleted. Stops the whole run |
| PT403 | `not_a_member` | not in this group, or the group is gone |
| PT403 | `not_owner` | only the owner may do this |
| PT403 | `not_a_friend` | only accepted friends can be added. Also for a user id that does not exist |
| PT404 | `member_not_found` | a member id that this group does not have |
| PT404 | `payment_not_found` | the payment to undo is not in this group |
| PT409 | `currency_mismatch` | not the currency of the group |
| PT409 | `currency_locked` | the group has an expense or a payment, so its currency stays |
| PT409 | `member_left` | this would change the balance of somebody who left |
| PT409 | `member_has_balance` | the balance is not zero |
| PT409 | `group_full` | 100 active people, or 500 with those who left |
| PT409 | `too_many_groups` | `save_group`: the person has 500 groups. `save_group_member`: the friend has 400 |
| PT422 | `sums_do_not_match` | payers or splits do not add up to the total |
| PT422 | `invalid_payload` | wrong form, type or limit, or something only a changed app sends |
| PT429 | `daily_limit` | too many writes, friend requests or added friends today |

Each key needs a text in English and German. `PT422 metadata_too_large` exists only for the sign-up.
What the app does with each code: decision 0004, rule 4.

### save_profile
Built in slice 6. Keys: `display_name` line(50), `default_currency` code (known from slice 14 on, otherwise
`invalid_payload`), `locale` text or null, and from slice 29 `avatar_path` text or null (section 5).

When the name or the picture really changes, every group in which the person is active gets a new number, and so
does the person's member row in it, in the order of the group ids. That is how a new name reaches the others. It
counts as several writes (`daily_limit`, section 1). The answer keeps `"rev": null`.

### save_group

| Key | Type | Required |
| --- | --- | --- |
| id | uuid; new group: random id | yes |
| name | line(80) | new group |
| type | `trip`, `home`, `couple`, `other` | new group |
| default_currency | code | new group |
| simplify_debts | boolean | no, default false |

Step 3 is different here. The caller is an active member of this group: it is an edit. Nobody has or had this id and it
has version 4: it is a new group. Everything else: `not_a_member`, also for a group that is deleted for good.

Checks: keys and types · in a `direct` group only `default_currency` is allowed, and nobody can make or choose the
type `direct` (`invalid_payload`) · a different currency while the group has a payment or an expense that is not
deleted: `currency_locked`.

A new group is refused when the caller is in 500 already (`too_many_groups`, checked last). It gets the caller as its
owner, in the same write: member id by section 6, both rows with number 1. The
app creates the same member row on the device and does not send it: this row counts as "on the server" as soon as
the group has a number.

The app sends `default_currency` through the outbox only if the group had no number yet **when the person made the
change**. The moment of sending does not count: the answer to the first request can arrive in between, and the new
currency would be lost. Later a change of the currency is `{"id", "default_currency"}`, online only. A hidden group
never goes through the outbox.

### save_group_member

| Key | Type | Required |
| --- | --- | --- |
| group_id | uuid | yes |
| id | uuid | yes. Real person: section 6. Placeholder: random id |
| user_id | uuid | real person |
| placeholder_name | line(50) | placeholder |

Checks: exactly one of the last two · not a `direct` group · the id fits. All three are `invalid_payload`, also
when the id belongs to another group or to the other kind of member. Then:

| The row | Real person | Placeholder |
| --- | --- | --- |
| is new | must be an accepted friend of the caller (`not_a_friend`), room for one more (`group_full`), added as `member` | room for one more, added |
| is active | nothing changes: `ok` with the number the row has, `groups.rev` stays | takes the name |
| has left | must be an accepted friend of the caller, room for one more; is active again as `member`, `left_name` is cleared, new `joined_at` | room for one more; is active again with this name |

When a real person is added or comes back, two more checks follow after `group_full`: the person has 400 groups
already (`too_many_groups`), and the caller has added 100 people today (`daily_limit`). Nobody is asked before a
friend adds them, so this must have an end.

There is no key for "add again": whoever saves a member wants them in the group.

### save_expense

| Key | Type | Required |
| --- | --- | --- |
| id | uuid; new expense: random id | yes |
| group_id | uuid | yes |
| description | line(200) | new expense |
| total_minor | amount | new expense |
| currency | code | new expense |
| split_method | see section 2 | new expense |
| expense_date | day | new expense |
| payers | list of `{"member_id", "paid_minor"}` | new expense |
| splits | list of `{"member_id", "owed_minor", "weight"}` | new expense |
| items | list of `{"label", "amount_minor", "member_ids"}` | for `itemized`; otherwise missing or empty |
| deleted | boolean | no. `false` is the same as missing |

The app always sends every key, and leaves out payers who paid nothing. The objects in the lists have exactly the
keys shown, `weight` too: it is null where section 6 says so. The place in the list of items is the position. The
label is required, so the form asks for it or fills one in. Checks 4 to 8 look at the expense as it would be after
this save. Only one thing changes without its key: when an expense gets another method than `itemized`, its old items
go away.

1. The id belongs to an expense of another group, or it is new and not version 4: `invalid_payload`.
2. The stored expense is deleted: `gone`.
3. `"deleted": true` for a stored expense: if somebody in it has left, `member_left`. Otherwise it gets
   `deleted_at`, `updated_by`, `updated_at` and a new number. Its content stays as it is, and the other keys are
   ignored. Done.
4. Keys, types, limits, nobody twice in a list, the weights and items of section 6: `invalid_payload`.
5. Not the currency of the group: `currency_mismatch`. Skipped for a deleted expense.
6. A member id that the group does not have: `member_not_found`.
7. Somebody who left: the rule in section 6, `member_left`. Skipped for a deleted expense.
8. The sums: `sums_do_not_match`.
9. The size, which counts as several writes (section 1): `daily_limit`.

A new id with `"deleted": true` is stored as a normal expense with `deleted_at`. So a first save that arrives
later gets `gone` and cannot bring it back.

### add_settlement
A payment:

| Key | Type | Required |
| --- | --- | --- |
| id | random id | yes |
| group_id | uuid | yes |
| from_member, to_member | uuid | yes, two different members |
| amount_minor | amount | yes |
| currency | code | yes |
| method | see section 2 | yes |
| note | line(200) or null | no |
| settled_on | day | yes |

An undo has exactly three keys: `id` (section 6), `group_id` and `reverses_id`. The server copies the rest from the
payment: from and to swapped, the same amount, currency, method and day, no note. The app fills its own row in the
same way.

1. The id is already in this group: `ok` with its number. Nothing changes, whatever the payload says. In another
   group: `invalid_payload`.
2. Keys and types: `invalid_payload`.
3. Payment: `currency_mismatch`, then `member_not_found`, then `member_left` if one of the two has left.
4. Undo: `payment_not_found`; an undo of an undo or a wrong id is `invalid_payload`; `member_left` if one of the
   two has left.

Any amount is fine, also more than the debt.

### remove_group_member (also: leave)
Keys: `group_id`, `id` (the member), both required.

1. An unknown key, or a `direct` group: `invalid_payload`. The way out of that one is `remove_friend`.
2. Unknown member: `member_not_found`. Already left: `gone`.
3. Somebody else, and the caller is not the owner: `not_owner`.
4. The balance (section 6) is not zero: `member_has_balance`.

Then the member gets `deleted_at`, the role `member` and, for a real person, `left_name`. If it was the owner, the
active real person who joined first is the next owner (same time: smaller member id); deleted accounts are skipped.
Both rows get the same number. If no such person is left, the group is deleted, also with placeholders in it.

### delete_group
Key: `group_id`. An unknown key, or a `direct` group: `invalid_payload`. Not the owner: `not_owner`. Open balances
do not stop it; the app asks first. The group gets `deleted_at`, and nobody can read or write anything in it any
more. Its rows are deleted 90 days later ("What is deleted for good").

### request_friend
Key: `email`. Spaces at both ends are cut off, then lower case; at most 254 characters, matching
`^[^\s@]+@[^\s@]+$`, not the caller's own address (`invalid_payload`).

The function never looks up whether the address has an account. The answer is always
`{"status": "ok", "rev": null}`. There is one open request per address: asking again changes nothing and does not
count. A new one counts for the daily 20. The server sends no email.

### answer_friend_request
Keys: `id` (the friendship), `accept` (boolean), both required.

First the keys (`invalid_payload`). Then `gone`, and nothing happens, when the id is not an open request that the
caller could see in `incoming_requests`. A request the caller declined earlier still counts as visible here.

- **Decline** (`false`): the server remembers that this person declined that person. The request stays as it is, so
  the person who asked sees no difference. No later request from them is shown either. The request is not even
  locked: a lock leaves a mark in the row (`xmax`), and the person who asked has the right to read the row.
- **Accept** (`true`): `friend_id` is set, `invited_email` removed, status `accepted`. Declined requests between the
  two are forgotten. An open request in the other direction stays open. The hidden group is created, or
  opened again with all its old content and a new number. A new one has the type `direct`, both people as `member`,
  number 1, and the currency of the person who asked (if none: of the other, then EUR). Its `created_by` is the
  person who accepted.

"Accept" is the only thing that confirms an address: the person who typed it now knows whose it is. The person who
accepts learns no address, only the name. Nothing else may tell it: not an answer, not an error, not a request that
disappears. Otherwise somebody could ask many addresses, accept a request, and see which of their own is gone.

### remove_friend
Key: `id` (the friendship). Another key: `invalid_payload`. Not there, or not one the caller may remove: `gone`.

- **Open request:** it is withdrawn, and the address is erased.
- **Accepted:** if the balance in the hidden group is not zero, `member_has_balance`. Otherwise the friendship ends
  and the hidden group is closed (`deleted_at` and a new number). Other groups that both belong to stay as they
  are.

### When an account is deleted
The trigger on `auth.users` also does this, for the groups in the order of their ids:
- Friendships and open requests of the person end, addresses in them are erased, and declines by or of them are
  forgotten. Requests that others sent to their address stay open, as for any address without an account.
- `left_name` is cleared wherever they left.
- They stay an active member, so that the others can still settle up. An owner passes the role on as above; with
  nobody to take it, the group is deleted. Hidden groups stay open.
- Every group with a member row of theirs gets a new number, and so does that row.
- Nobody can read their pictures any more, and `avatar_path` is null. The files themselves can only be deleted through
  the storage service, never with SQL: that would leave them there without a row. The function for this comes in phase 2.
  It finds them with `private.avatar_owner(name)`, which is the first part of the path, when the profile with this id
  has the status `deleted`.

### What is deleted for good
Three jobs (`private.clean_up_accounts`, `clean_up_friendships` and `clean_up_groups`, every night in small steps)
delete rows that nobody can open or needs any more. They never wait for a row that somebody is using: that one follows
in the next run. A very large group can take more than one night.

| What | When |
| --- | --- |
| A group with everything in it, after the owner deleted it or the last person left | 90 days later |
| A group in which somebody deleted the account, and no active member with an account is left. A disabled account counts as one, because it can come back | the next night |
| The hidden group of two friends | the next night, when both accounts are deleted, or one of them and it was closed. Otherwise never: it can open again |
| Friendships and requests of a deleted account | the next night |
| A friend request that is open or was withdrawn | 90 days after it was made. Only the age counts, so it tells nothing about the address |
| An account that never confirmed its address | 30 days after it was made, but not within an hour after a code was sent |
| Answers, counters and the counts of a day (another job, `private.purge_sync_log`) | after 90 days |

- Profiles stay, without anything personal: expenses of others point to them.
- For an app that was offline for months nothing is different: a deleted group is missing in `sync_overview`, and every
  change for it gets `not_a_member`. For this the server remembers the ids of these groups (`removed_groups`), nothing
  else. Otherwise a waiting change could make the group again, above all after a new `epoch`, when the app sends a
  group that is not on the server like a new one. An answer to a request that is gone gets `gone`.
- A restored backup also brings back what the jobs have deleted since. The next nights delete it again. Only accounts
  that were deleted since then have to be deleted again by hand, before apps use the database.

## 4. Reading

### sync_overview()
Everything always comes complete. What is missing in a list is gone. The order means nothing.

```json
{
  "epoch": 1,
  "me": {
    "id": "b0b00000-0000-4000-8000-000000000002",
    "display_name": "Ben Roth",
    "avatar_path": null,
    "default_currency": "EUR",
    "locale": "de",
    "status": "active"
  },
  "groups": [
    {"id": "60000000-0000-4000-8000-000000000003", "rev": 5}
  ],
  "friends": [
    {
      "id": "f0f00000-0000-4000-8000-000000000006",
      "user_id": "a11a0000-0000-4000-8000-000000000001",
      "name": "Ana Silva",
      "avatar_path": null,
      "direct_group_id": "4264b7ab-a6df-5ff4-8e14-f2f6648c01db"
    }
  ],
  "outgoing_requests": [
    {
      "id": "f0f00000-0000-4000-8000-000000000007",
      "email": "lena@example.com",
      "created_at": "2026-12-23T10:00:00.000000+00:00"
    }
  ],
  "incoming_requests": [
    {
      "id": "f0f00000-0000-4000-8000-000000000008",
      "user_id": "c1e00000-0000-4000-8000-000000000009",
      "name": "Cleo Marin",
      "avatar_path": null,
      "created_at": "2026-12-23T11:00:00.000000+00:00"
    }
  ]
}
```

- `groups`: every group in which I am active, hidden groups included. A hidden group without an entry in `friends`
  belongs with somebody who deleted their account: the Friends page shows it as "Deleted user" until its balance is
  0. It cannot be left or closed any more.
- `friends`: accepted ones. `id` is the friendship.
- `outgoing_requests`: my open ones, also those that were declined, and those to people who are my friends by now. The
  server says nothing about that. The person can withdraw them.
- `incoming_requests`: open requests to my own confirmed address. Left out are those of disabled accounts, of
  people I declined, of people who are my friends already, and my own.
- For an account that is not active all lists are empty, and only `me` says why.
- So first of all: `me` is null, has another id than the open database, or is not `active`: the app stops and
  changes nothing. A disabled account must not lose its local data.

### sync_group(p_group_id uuid, p_after bigint default 0, p_limit int default 100)
`null` when I am not an active member of this group or it does not exist. The app then only stops loading; whether
a group is removed from the device is decided by `sync_overview`.

`p_after` null or below 0 counts as 0. `p_limit` is cut to 1 to 100; null is 100. The whole answer is
made in memory, and 100 large expenses are a lot already.

```
{
  "group":       {id, name, type, default_currency, simplify_debts, created_by, created_at, updated_at, rev},
  "members":     [{id, user_id, name, avatar_path, role, rev, deleted_at}],
  "expenses":    [{id, description, total_minor, currency, split_method, expense_date,
                   created_by, updated_by, created_at, updated_at, deleted_at, rev,
                   "payers": [{member_id, paid_minor}],
                   "splits": [{member_id, owed_minor, weight}],
                   "items":  [{position, label, amount_minor, "member_ids": [uuid]}]}],
  "settlements": [{id, from_member, to_member, amount_minor, currency, method, note, settled_on,
                   reverses_id, created_by, created_at, rev}],
  "next_after":  number,
  "has_more":    boolean
}
```

- Every key is always there; empty lists are `[]`. Section 8 has a full example.
- `members`, `payers`, `splits` and `member_ids` are sorted by member id, `items` by position.
- **`group` and `members` come complete with every page**, also members who left. So no page mentions a person
  the device does not know. A member row is never deleted for good, and the app never removes one because it is
  missing. Only a whole group goes.
- **`expenses` and `settlements` are the page:** the rows with a number above `p_after`, in the order of their
  numbers, both kinds together. Deleted expenses come like all others, with `deleted_at` and all their parts.
- **A page never ends in the middle of a number.** After `p_limit` rows it goes on until all rows with the same
  number are in, so it can be longer than `p_limit`.
- `has_more`: there are rows with a higher number than the last one of this page.
- `next_after`: with `has_more` the number of the last row, otherwise `groups.rev`. The app asks again with it as
  `p_after` until `has_more` is false. Only then does it show balances.
- One answer is one moment. That needs every function it calls to be `stable` too: a `volatile` one looks at a
  later moment. A row that changes between two pages gets a higher number and comes again later.

### Names and pictures

| Member | `user_id` | `name` | `avatar_path` |
| --- | --- | --- | --- |
| active person | set | the name in the profile now | the picture now |
| person who left | set | `left_name` | null |
| placeholder, also a removed one | null | `placeholder_name` | null |
| disabled account | set | as above | null |
| deleted account, also one that left before | set | null: the app shows "Deleted user" | null |

An active account without a name gives null too. Only a changed app gets past the profile setup, so nothing more is
done about it.

A disabled account loses its picture for friends too, and gets it back when it is active again. Disabling and
enabling do not change `rev`: the function for it (phase 4) has to give the groups of the person a new number, like a
new picture does.

They come only from functions that check who asks. Nobody can read another profile, and no answer contains an
address, a status or a last visit of somebody else.

The app finds the name for `created_by` and `updated_by` through `user_id` in `members`: whoever writes in a group
has a member row in it.

## 5. Live signal and pictures

### Live signal (slice 28)
- Whenever `groups.rev` rises, the server sends a private Broadcast: topic `group:<group id>`, event `changed`,
  payload `{}`. Realtime adds a random `id` to it. A new group sends nothing, because nobody can listen yet. The
  person who made the change gets the message too.
- Only active members can listen. Nobody can send. A topic in another form gets the same answer as a group of other
  people: the channel reports an error, and Realtime takes 5 seconds for that. Access is checked when the channel is
  joined and when the token is renewed.
- The app joins with `private: true`, and only while a group is open that has a number from the server. On the
  message, and when the channel reports `subscribed`, it syncs. The signal can get lost, so it never replaces the
  normal sync.

### Profile pictures (slice 29)
- Private bucket `avatars`, at most 204,800 bytes, only `image/jpeg`. Path: `<user id>/<random id>.jpg`. A migration
  makes it. The server checks only the type that the app names, not the content.
- **So the app trusts no picture.** It stops a download after 204,800 bytes, counted after unpacking, and reads width and
  height before it decodes: a small file can claim to be huge. More than 2,048 pixels on one side, or a file that cannot
  be shown, counts as no picture, and the app shows the initials.
- Add: only in the own folder, only with such a name, at most 3 files. Delete: only in the own folder. Replace:
  nobody. Read: the own folder, and the file in the `avatar_path` of a person whose picture section 4 shows me.
- Only the simple requests work: `upload` without `upsert`, `download`, `list`, `remove`. A picture of somebody else can
  only be downloaded. Nobody can copy a file or make a link to it, not even to the own one: a link would still work after
  the account was disabled or deleted. A file that I may not read gets the same answer as one that does not
  exist. An account that is not active can do nothing here.
- Refused uploads have the status 403. The message is `too_many_pictures` for the fourth file, `daily_limit`, or
  `metadata_not_allowed` for a file with data of its own, with a `Content-Encoding` or with a `Cache-Control` that lets
  public caches keep it. What `supabase_flutter` sends by itself is fine. The database counts when the file is stored,
  so uploads at the same moment do not get past the limits.
- A new picture needs a connection: list the own folder, upload the file, save `avatar_path` in the local profile
  and let the outbox send it. After `ok`, delete the files that were in the list. Not "every other file": a second
  device may just have uploaded one. If there are 3 files already, first delete those that are not the current
  picture. `null` removes the picture, and its file after `ok`.
- `save_profile` accepts only a path in the own folder with such a name. It does not check that the file exists;
  without one the app shows the initials.

## 6. Rules that both sides compute

### Ids
UUID version 5: `extensions.uuid_generate_v5(namespace, name)` in SQL, `Uuid().v5(namespace, name)` in Dart. All
names in lower case. Both test suites use the values of section 8.

| Row | Id |
| --- | --- |
| Real member | v5(group id, user id) |
| Undo of a payment | v5(payment id, `reversal`) |
| Hidden group of two friends | v5(smaller user id, larger user id). Only the server makes it; the app reads `direct_group_id` |
| Friendship | made by the server |
| Everything else | random, version 4, made by the app |

So there is one hidden group per pair, however often two people become friends again. Whoever tries to use its id
gets the same answer whether it exists or not.

### Sums
- Sum of `paid_minor` = `total_minor`, and sum of `owed_minor` = `total_minor`. No amount below 0.
- The app calculates `owed_minor` once with expense_core when the person saves. Nobody calculates it again.

### Weights and items

| Method | `weight` of every split | Items |
| --- | --- | --- |
| `equal`, `exact` | null | none |
| `percent` | 0 to 10000 basis points, together 10000 | none |
| `shares` | 0 to 1000000, at least one above 0 | none |
| `adjustment` | -10^12 to 10^12 minor units, together at most the total | none |
| `itemized` | null | 1 to 100. Each has 1 to 100 people, nobody twice. All of them together are exactly the people with a split |

- Everyone who takes part has a split, also with `owed_minor` 0.
- The items need not add up to the total: the rest is tax, tip or a discount.
- The server does not recalculate shares from weights.

### Balance

```
net(member) = sum(paid_minor) - sum(owed_minor) + payments made - payments received
```

Deleted expenses do not count. A payment and its undo both count, so together they are zero.

The server adds up as `numeric` and is always exact. expense_core throws a `RangeError` when a net is beyond the limit
of `Money` (2^53 - 1), which takes more than 9,007 entries of the largest size. The app catches it for each group and
shows "Balance not available" there. Totals over several groups and the balance with a friend leave this group out and
say so. So one group cannot take the balances of the others away.

The app leaves out every row that is not in the currency of the group, because expense_core refuses to add two
currencies. That can be a rejected change (decision 0004, rule 6), or for a moment a row that was loaded while a
waiting change held back the new currency of its group.

### Leaving and removing
- The server asks one thing: is the net of this member 0?
- The app is stricter, because debts in a circle can hide behind a net of 0. It offers "Leave" and "Remove" only
  when nothing waits or was rejected in this group, the net is 0, and no debt on the screen includes this person.

### After somebody left
Rule for an expense, if somebody who left is a payer or has a split, in the stored version or in the new one:
- Description and date can change.
- Total, currency, method, payers, splits and items must stay the same. The order of payers and splits does not
  matter.
- It cannot be deleted, and it cannot be new.

A payment from or to somebody who left cannot be added or undone. In all these cases the way out is to add the
person again. That works for placeholders too. It needs room for one more active person (`group_full`). A real person can only be
added by one of their friends, and not at all after deleting the account: then the amounts stay as they are. In forms
the app offers only active members.

## 7. Orders of events

### One run of the sync
1. `sync_overview`. Check `me` and `epoch`, take over the lists, remove the groups that are missing (decision 0004,
   rules 3, 7 and 8).
2. Send what waits.
3. `sync_group` for every group whose number in step 1 is not its cursor, and for every group that got an answer in
   step 2, until `has_more` is false.

- An error that is tried again later ends step 2, not the run. After `daily_limit`, step 2 goes on with other
  changes, and ends after three such answers for one kind of thing, or after one for a group or a payment: the limit
  for added friends must not hold back expenses. Otherwise `daily_limit` would also keep the changes
  of the others away until the next day. Only an error that stops the run (decision 0004, rule 4), or no
  connection, ends it.
- After an answer with the number R, the cursor of that group becomes at most **R - 1** (decision 0004, rule 2). Not
  R: the row with exactly this number can be the work of somebody else (the same undo on two
  phones, `gone`), and it may have been skipped while ours waited. It has to come again, otherwise the two devices
  keep different rows.
- For rule 1 of decision 0004 a rejected change counts as waiting until it is sent again or discarded.

### In which order the app sends
Profile, groups, members, expenses, payments. Within one kind: the oldest change first, so a payment goes before
its undo. Changes that met the daily limit go last within their kind.

A row is sent only when everything it names has a number from the server: the group, the members in it, the payment
it undoes. Until then it waits, also when the thing it needs was rejected. "Discard" for a group, a member or a
payment that the server never had also discards what needs it, after a question. An undo that stayed alone would
change the balance. A payment that was rejected has no "Undo", only "Try again" and "Discard".

### What happens when

| Event | Result |
| --- | --- |
| Two phones add the same friend offline | Same id. The first adds the row, the second gets `ok` and changes nothing, even if that person is no friend of the second one |
| Two phones add a placeholder "Tom" offline | Two people named Tom. The owner can remove one while the balance is 0 |
| A group is created offline with members and expenses | Sent in the order above. If the group is rejected, nothing else of it is sent |
| An expense arrives for somebody who was removed | `member_left`. It stays visible as "Not saved for the others". "Try again" works after the person was added again |
| An expense arrives with a member that the group never had | `member_not_found`. The app avoids it by waiting |
| A change arrives for a deleted group, or from somebody who was removed | `not_a_member`. The next `sync_overview` no longer lists the group, and the app removes it with its waiting changes and says how many were not saved |
| An offline rename arrives for a placeholder who was removed | They are active again with the new name. The last change wins. In a full group: `group_full` |
| Two people edit the same expense offline | The second one to arrive replaces the first completely |
| Somebody edits an expense that was deleted | `gone`; the app marks it as deleted |
| Two phones delete the same expense | `ok` and `gone`: the same result |
| Created and deleted offline, and the first save arrives late | The deletion left a row, so the first save gets `stale` or `gone` |
| A payment is repeated after 90 days | `ok` with the number it has. Never a second payment |
| An expense is repeated after 90 days | Counts as a new change and replaces what is there, or `gone` |
| An added member is repeated after 90 days | `ok`. If they left meanwhile, they are active again |
| Two phones undo the same payment | Same id, so one row. Both get `ok`, and both load the row of the first one |
| Two people record the same payment, each on their own phone | Two payments: the server cannot know that they are the same. The list shows both, and one of them is undone |
| An undo arrives before its payment | Only a changed app does this: `payment_not_found`, nothing is stored. Sent again after the payment, it works |
| The currency changes while somebody's expense waits | `currency_mismatch`. It does not count in the balance (decision 0004, rule 6). Saving it again in the new currency works |
| The app missed the answer to a new group and sends it again with another currency | Works as long as nothing was added |
| The currency of a new group is changed while its first request is on the way | It goes out with the next request, although the group has a number by then |
| A deletion is refused, because somebody in the expense has left | The expense stays in the list as "Not saved for the others". It does not count on this device, until "Discard" brings it back |
| The owner leaves | The person who joined first is the owner |
| The last real person leaves | The group is deleted, also when placeholders owe each other something |
| Two people leave at the same moment | The lock of the group puts them in a row; the second one is the last |
| An expense and a leave arrive at the same moment | The lock again. Expense first: `member_has_balance`. Leave first: `member_left` |
| Leaving or deleting a group is repeated with a new operation id, for example after the app was closed before the answer came | `not_a_member`; the next run removes the group |
| Somebody leaves and comes back | Same member row, new name shown. A device that removed the group starts at 0 and gets everything |
| Two people ask each other | Both see the request of the other. The first "Accept" makes them friends. The other request stays in the list of the person who sent it, until they withdraw it. The friend does not see it any more, and accepting it gives `gone` |
| A friend is added who has 400 groups already | `too_many_groups`. The member stays on this device as "Not saved for the others". "Try again" works when the friend has left a group |
| A request goes to an address without an account | `ok`, and it waits. Whoever signs up with this address and confirms it sees it |
| A request goes to somebody who is a friend already | `ok`, it stays open, and the friend does not see it. Anything else would tell whose address it is |
| A declined person asks again | `ok`. The other one does not see it |
| A request is withdrawn while the other one accepts | The first one counts. If it was "Accept", "Withdraw" ends the new friendship |
| A friend is removed and has an expense for two waiting | Like a deleted group: `not_a_member` |
| A backup is restored (new `epoch`) | Rule 8 of decision 0004. The app sees it in step 1 and does step 3 before step 2. A group or member that stayed for a waiting change and is not on the server is then sent like a new one, with all keys. A hidden group cannot be sent: it is removed with its waiting changes, and the app says how many |
| The data of a browser was copied to another computer, so two devices have one device id | `stale` twice in a row for the same change. The app then takes a new random device id and sends it once more. Counting up could take thousands of requests |
| The owner's account is disabled | Nothing changes for the group, only the picture is not shown. The account can come back |
| An app that was offline for months has changes for a group that is deleted for good | `not_a_member`, as on the day after it was deleted |

## 8. Worked example

Ana and Ben are friends. All values fit together: use them as test data.

| Id | |
| --- | --- |
| Ana, Ben (users) | `a11a0000-0000-4000-8000-000000000001`, `b0b00000-0000-4000-8000-000000000002` |
| Group | `60000000-0000-4000-8000-000000000003` |
| Ana as a member | v5(group, Ana) = `d5089821-ec6e-5ec3-a97c-3512e2c1324b` |
| Ben as a member | v5(group, Ben) = `3cd922ad-efeb-5cb7-ab1e-266b5834763a` |
| Expense, payment | `e0e00000-0000-4000-8000-000000000004`, `d0000000-0000-4000-8000-000000000005` |
| Undo | v5(payment, `reversal`) = `37f2cb5f-92f0-5fb3-a426-87cee448f39f` |
| Their hidden group | v5(Ana, Ben) = `4264b7ab-a6df-5ff4-8e14-f2f6648c01db` |

**1. Ana creates the group.** `save_group`, with all four parameters. Answer: `{"status": "ok", "rev": 1}`

```json
{
  "p_op_id": "0b000000-0000-4000-8000-000000000011",
  "p_device_id": "de000000-0000-4000-8000-000000000010",
  "p_device_seq": 1,
  "p": {
    "id": "60000000-0000-4000-8000-000000000003",
    "name": "Lisbon Trip",
    "type": "trip",
    "default_currency": "EUR",
    "simplify_debts": false
  }
}
```

**2. Ana adds Ben.** `save_group_member`, from here on only `p`. Answer: `{"status": "ok", "rev": 2}`

```json
{
  "group_id": "60000000-0000-4000-8000-000000000003",
  "id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a",
  "user_id": "b0b00000-0000-4000-8000-000000000002"
}
```

**3. Ana paid 30.00 for both.** `save_expense`. Answer: `{"status": "ok", "rev": 3}`. Nets: Ana +15.00, Ben
-15.00.

```json
{
  "id": "e0e00000-0000-4000-8000-000000000004",
  "group_id": "60000000-0000-4000-8000-000000000003",
  "description": "Dinner",
  "total_minor": 3000,
  "currency": "EUR",
  "split_method": "equal",
  "expense_date": "2026-12-20",
  "payers": [{"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "paid_minor": 3000}],
  "splits": [
    {"member_id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a", "owed_minor": 1500, "weight": null},
    {"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "owed_minor": 1500, "weight": null}
  ],
  "items": []
}
```

**4. Ben pays 15.00 back.** `add_settlement`. Answer: `{"status": "ok", "rev": 4}`. Both nets are 0.

```json
{
  "id": "d0000000-0000-4000-8000-000000000005",
  "group_id": "60000000-0000-4000-8000-000000000003",
  "from_member": "3cd922ad-efeb-5cb7-ab1e-266b5834763a",
  "to_member": "d5089821-ec6e-5ec3-a97c-3512e2c1324b",
  "amount_minor": 1500,
  "currency": "EUR",
  "method": "cash",
  "note": "Dinner",
  "settled_on": "2026-12-21"
}
```

**5. It was a mistake, Ana undoes it.** `add_settlement`. Answer: `{"status": "ok", "rev": 5}`. Ana +15.00, Ben
-15.00 again. If Ben undoes it too, he gets the same answer, and nothing changes.

```json
{
  "id": "37f2cb5f-92f0-5fb3-a426-87cee448f39f",
  "group_id": "60000000-0000-4000-8000-000000000003",
  "reverses_id": "d0000000-0000-4000-8000-000000000005"
}
```

**6. Ben loads the group on a new phone.** `sync_group` with `p_after` 0. With `p_limit` 2 the first page would
hold the expense and the payment, `"next_after": 4` and `"has_more": true`.

```json
{
  "group": {
    "id": "60000000-0000-4000-8000-000000000003",
    "name": "Lisbon Trip",
    "type": "trip",
    "default_currency": "EUR",
    "simplify_debts": false,
    "created_by": "a11a0000-0000-4000-8000-000000000001",
    "created_at": "2026-12-20T18:00:00.000000+00:00",
    "updated_at": "2026-12-20T18:00:00.000000+00:00",
    "rev": 5
  },
  "members": [
    {
      "id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a",
      "user_id": "b0b00000-0000-4000-8000-000000000002",
      "name": "Ben Roth",
      "avatar_path": null,
      "role": "member",
      "rev": 2,
      "deleted_at": null
    },
    {
      "id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b",
      "user_id": "a11a0000-0000-4000-8000-000000000001",
      "name": "Ana Silva",
      "avatar_path": null,
      "role": "owner",
      "rev": 1,
      "deleted_at": null
    }
  ],
  "expenses": [
    {
      "id": "e0e00000-0000-4000-8000-000000000004",
      "description": "Dinner",
      "total_minor": 3000,
      "currency": "EUR",
      "split_method": "equal",
      "expense_date": "2026-12-20",
      "created_by": "a11a0000-0000-4000-8000-000000000001",
      "updated_by": "a11a0000-0000-4000-8000-000000000001",
      "created_at": "2026-12-20T21:00:00.000000+00:00",
      "updated_at": "2026-12-20T21:00:00.000000+00:00",
      "deleted_at": null,
      "rev": 3,
      "payers": [{"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "paid_minor": 3000}],
      "splits": [
        {"member_id": "3cd922ad-efeb-5cb7-ab1e-266b5834763a", "owed_minor": 1500, "weight": null},
        {"member_id": "d5089821-ec6e-5ec3-a97c-3512e2c1324b", "owed_minor": 1500, "weight": null}
      ],
      "items": []
    }
  ],
  "settlements": [
    {
      "id": "d0000000-0000-4000-8000-000000000005",
      "from_member": "3cd922ad-efeb-5cb7-ab1e-266b5834763a",
      "to_member": "d5089821-ec6e-5ec3-a97c-3512e2c1324b",
      "amount_minor": 1500,
      "currency": "EUR",
      "method": "cash",
      "note": "Dinner",
      "settled_on": "2026-12-21",
      "reverses_id": null,
      "created_by": "b0b00000-0000-4000-8000-000000000002",
      "created_at": "2026-12-21T09:00:00.000000+00:00",
      "rev": 4
    },
    {
      "id": "37f2cb5f-92f0-5fb3-a426-87cee448f39f",
      "from_member": "d5089821-ec6e-5ec3-a97c-3512e2c1324b",
      "to_member": "3cd922ad-efeb-5cb7-ab1e-266b5834763a",
      "amount_minor": 1500,
      "currency": "EUR",
      "method": "cash",
      "note": null,
      "settled_on": "2026-12-21",
      "reverses_id": "d0000000-0000-4000-8000-000000000005",
      "created_by": "a11a0000-0000-4000-8000-000000000001",
      "created_at": "2026-12-21T09:05:00.000000+00:00",
      "rev": 5
    }
  ],
  "next_after": 5,
  "has_more": false
}
```

## 9. Decisions made here

Where the other docs were silent, this file takes the simplest behaviour people know from bill-splitting apps.

1. Any member may edit the group, add people, change or delete any expense, and undo any payment. Only the owner
   removes others and deletes the group.
2. Leaving is `remove_group_member` with one's own row. Changing the currency is `save_group`, called online.
3. An expense with somebody who left keeps its amounts until they are added again. This is stricter than "the
   balance must not change": it also protects who owes whom, and both sides can check it without calculating.
4. Saving a member who left adds them again. There is no separate function for it.
5. A deleted, unknown or foreign group gives one and the same error.
6. The hidden group belongs to the server and has a version 5 id, so there can only be one per pair. It closes when
   the friendship ends, only at balance 0, and opens again with its history.
7. Requests in both directions do not become a friendship by themselves. Somebody taps "Accept".
8. Requests from somebody who was declined are never shown again. The way back: the person who declined asks them.
   When both declined, there is none in phase 1.
9. Open requests stay until they are accepted or withdrawn, at most 90 days. Asking again does not make one younger.
   20 new ones a day.
10. Somebody who deletes the account stays in the group as "Deleted user", so that debts can still be settled.
11. An undo takes the day and the method of the payment. The history shows both rows.
12. A friend can be added without being asked. The limits (100 added people a day, 400 groups) keep this in bounds; "Block
    a person" follows in phase 2.
13. 100 active people per group, and 100 items per expense. People who left do not count: otherwise the places of a group
    could be used up for good, and nobody could be added again. All rows together are limited to 500, because the
    whole list comes with every page.
