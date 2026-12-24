# Security and privacy

The promise: people's spending is private. Only the members of a group see its expenses. The admin
app never shows them, only a copy of text that someone reported.

The limit: expenses are not end-to-end encrypted. Whoever can open the Supabase project (dashboard,
database password or a secret key) can read them, and so can the hosting provider. So never
promise in public that the people running the app cannot read them.

This file describes the target. What is built already is ticked in [phases/](phases/).

## Users and groups
- Row Level Security on every table. A user reaches only groups they belong to, checked by the helper
  `private.is_group_member(group_id)`.
- **Only functions:** the API shows the schema `api` and nothing else. It holds functions and no table, so the
  limits of the functions cannot be avoided. Row Level Security stays as the second wall. A migration makes this
  setting, not the dashboard, and tests check it.
- **Writes:** apps have no right to insert, update or delete in any table. Every write goes through a
  database function that checks who is asking, whether they belong to the group, the size of the data and
  a daily limit. The server sets the author, roles and status itself. See
  [decision 0004](decisions/0004-sync-and-write-path.md).
- Placeholder members have no login; they cannot be used to read anything.
- Settlements and logs are append-only. A wrong payment is undone by a new row.
- **Email addresses** are never shown to other members, who see only a name and a picture. They stay in
  Supabase Auth. The one copy is the address someone typed into a friend request; it is removed when the
  request is accepted or withdrawn.
- **Someone who left a group** stays in its old expenses with the name of that day, without a picture.
  They no longer see the group, and the group does not see their later names and pictures.
- **Friend requests** need the exact email address. The answer is the same whether that address has an
  account or not, a declined request looks like an open one, and the number of requests is limited.
  Only an accepted friend can be added to a group as a real member. Nobody is asked before that, so there are
  limits: how many friends one person can add in a day, and up to how many groups a person can be added.
- **Live updates** carry no content. The message only says that a group changed; the app then asks for the
  changes under the normal access rules.
- **Photos** lie in private storage with the same access rules. A profile photo is saved again before the
  upload, so the place where it was taken is not in the file. Only the person, friends, people in the same group and
  somebody they sent a friend request can load it, the last one until "Decline". Nobody can make a
  link to it, not even the person themselves, and nobody else sees a list of files. So it is closed at once when the
  account is disabled or deleted. The server refuses packed files and does not look into a picture, so the app checks
  its size before it shows one. Receipts follow in Phase 2.
- **Nothing stays longer than needed.** Nightly jobs delete for good: groups 90 days after they were deleted, groups
  in which only deleted accounts are left, friend requests after 90 days, and accounts that never confirmed their
  address after 30 days. A request goes by its age alone, so its end says nothing about the address. Picture files
  of deleted accounts are closed at once; the files themselves are deleted by a function that comes in Phase 2. The log
  of Supabase Auth still holds the address of a deleted account; emptying it follows in Phase 4.

## Sign-in
- There are no passwords. People sign in with an 8-digit code by email that is valid for 10 minutes and
  works once, later also with Google or Apple.
- Supabase's own address for passwords stays reachable. The server therefore refuses every sign-in by
  password, wants a confirmed address, and accepts no password under 15 characters.
- Links that carry a ready-made session are refused. Otherwise a link could sign someone in to a
  stranger's account.
- "Sign out on all devices" ends every session of the account.
- A saved session is used only for the person whose database is open on this device. While somebody uses the
  device, nobody else can sign in there: the first person has to sign out before.
- When another tab of the browser signs in another person, everything that is open closes, forms too.

## Encryption and protection of data
"Phase" says when it is built. The reasons are in [decision 0005](decisions/0005-phase-1-packages.md).

| Data | Protection | Phase |
| --- | --- | --- |
| Traffic between app and server | TLS. A release build refuses a server address without https, except localhost | 1 |
| Database and files on the server | Encrypted disks (AES-256, by Supabase). The real protection is the access rules, so most tests go there. No encrypted columns: the server could not check the sums any more | 1 |
| Saved sign-in on a phone | Encrypted; the key lies in the Android Keystore or the iOS Keychain | 1 |
| Saved sign-in in a browser | Not encrypted: the key would lie next to it. Strict script rules (Content-Security-Policy) keep foreign scripts out | 2, before the web app goes online |
| Expenses in the phone's database | The phone's own storage encryption and the separation between apps. No second encryption | 1 |
| Expenses in a browser | Only the browser profile protects them. Sign out on a shared computer | 1 |
| Copies outside an Android phone | No Google backup and no copy to a new phone. People sign in there and everything loads again | 1 |
| Copies outside an iPhone | The database is left out of iCloud and computer backups | 2, before the first iPhone tester |
| Shared phone or browser | One database per user. Signing out sends what waits, says what would be lost, asks, and then empties the database. If that is interrupted, or another tab does not let go of the database, the app tries again every few seconds and at every start, and the welcome page says that data is left | 1 |
| Backups of the hosted database | Encrypted with `age` before upload. Only the owner has the private key | 2 |

## Admins
See `docs/diagrams/admin_diagram.md`.
- Roles live in `admin_users`: super_admin, support, viewer.
- The admin app signs in with Supabase Auth and must use MFA (TOTP).
- Admins have no direct table access. The role that Edge Functions use (`service_role`) has no rights on
  expenses, payments and comments either, so a mistake in a function cannot return them. Every action
  is an `admin-*` Edge Function that:
  1. verifies the JWT,
  2. looks up the caller in `admin_users` and checks the role for this action,
  3. validates input,
  4. reads only `admin_v_*` aggregate views, account metadata, or `reports.snapshot`,
  5. writes a row to `admin_audit_log`,
  6. returns.
- Never returned to admins: expense amounts, descriptions, notes, receipt photos, comments.
  Reported content reaches admins only as the snapshot copy stored with the report.
- Legal data requests: super_admin only, logged with a reason, described in the privacy policy.

| Module | super_admin | support | viewer |
| --- | --- | --- | --- |
| Overview, cost monitor, health | yes | yes | yes (read) |
| Users (search, disable, deletion requests) | yes | yes | no |
| Reports and moderation | yes | yes | no |
| Announcements | yes | yes | no |
| Support inbox | yes | yes | no |
| App config, feature flags, maintenance | yes | no | no |
| Admin accounts, audit log | yes | no | no |

## Secrets
- Apps receive only `SUPABASE_URL` and `SUPABASE_ANON_KEY`.
- The setting `SUPABASE_ANON_KEY` holds the publishable key (`sb_publishable_...`). It is public: the
  access rules protect the data, not this key.
- Secret keys (`sb_secret_...`, the old service-role key) live only in Supabase. `check.sh` fails when one
  is in the repo. Third-party keys live only in Supabase secrets and GitHub secrets.
- `.env`, `config/dev.json`, keystores and `key.properties` are git-ignored, and Claude Code is
  blocked from reading or editing them (`.claude/settings.json`, `.claude/hooks/`).

## Abuse and limits
- Rate limits on Edge Functions that send email or push, on invites, and on all admin functions.
- Size limits: photos compressed to about 200 KB and capped per user; text fields have lengths.
- Repeated failed admin sign-ins raise an alert.

## Logging
- No email addresses, tokens or expense content in logs. The user app has one log function, which takes a
  fixed text and an error code, never an error's own message.
- Crash reporting is opt-in and strips personal data.

## What the test stores, and for how long
The privacy notice (`apps/landing/privacy.html`, German in `apps/landing/de/`) promises this to the testers.
Whoever changes what is stored, for how long, or which company gets it, changes the notice too.

| Data | Where | How long |
| --- | --- | --- |
| Email address, time of the last sign-in | `auth.users` | until the account is deleted. Whoever types in a new address creates an account without a name, also when nobody ever uses the code |
| IP address and browser or app of each sign-in | `auth.sessions` | until the sign-out there or the deletion of the account. Without either, a session never ends. After a sign-out without a connection it stays too, and when the server no longer accepts the short-lived token at that moment, for example because the clock of the device is behind |
| Email address with every sign-in and sign-out | `auth.audit_log_entries` | never removed, not even with the account. So **Authentication > Audit Logs > Write audit logs to the database** must be off in the hosted project |
| IP address, path, browser or app, and the email address at the sign-in | logs of Supabase | 1 day on the free plan. Supabase may keep its system logs until 365 days after a project is deleted |
| Operation ids, device ids, writes per day | `client_ops`, `device_counters`, `daily_writes` | 90 days |
| Friends, friend requests, who declined whom | `friendships`, `declined_friend_requests` | the address in a request: until it is accepted or withdrawn. The rest: until the account is deleted |
| Groups, members, expenses, payments, `activity_log` | our tables | until the test ends, or longer if FairNex goes on. A deleted row only gets `deleted_at` and keeps its content |
| Mails with the code | folder "Sent" of the Gmail account | emptied by hand once a month, also the bin. Google's own backups: up to 6 months more |
| Backups | GitHub, and one encrypted copy on a USB stick | GitHub 35 days. The stick up to 70 days, because old copies are deleted there once a month |

- **People without FairNex** are in the data too: as a placeholder name, or as the address in a friend request.
  They get no mail about it and have the same rights as users.
- Supabase, Cloudflare, Google (Gmail) and GitHub get data in the test. Nobody else does. A backup is made on GitHub's
  machine, so the data is readable there for a short time before it is encrypted.
- Supabase's servers send a cookie against automated attacks (`__cf_bm`, 30 minutes). Our own code sets none.

## User rights
- Export all my data (JSON and CSV) from Account.
- Delete my account: profile anonymised, personal fields removed; shared expenses stay for the
  other members with the name shown as "Deleted user".
- Until the app can do both (phase 4), people write an email and the owner does it by hand: deleting the user in
  Supabase Auth starts the trigger that clears the profile. The trigger leaves two things behind that the notice calls
  deleted, so remove them by hand too: groups that nobody can open any more, with everything in them, and the rows of
  the person in `friendships`. Keep the request for at least 70 days: after a restore, also into a new project, all
  deletions since that backup are done again.
- Other people's open friend requests to a deleted address stay until they withdraw them or the person asks us to
  remove them. Titles and notes that contain a name stay too.

## What we do not do
Public texts must not claim more than this.
- Expenses are not end-to-end encrypted. A lost key would mean lost expenses, and the server could not
  check the sums any more.
- Someone who holds an unlocked phone can open the app and see its data. So can someone who uses the same
  browser profile while a person is signed in.
- "Sign out on all devices" does not erase what another device has already stored. That device shows the
  sign-in page, at the latest after about an hour when it is online. A device that already asked to sign in again
  keeps showing its data. The question before it says both.
- When the server has ended a session, the copy on that device stays, also when somebody else signs in there. It
  goes when its owner signs in there again and signs out.
- Someone in the same group, or a friend, can add an expense whenever a person tries to leave the group or to end the
  friendship. A balance that is not zero then keeps them in. The way out: delete that expense or settle it,
  then leave. A friend can also add a person to groups, and these stay after the friendship has ended. "Block a
  person" follows in Phase 2.
- Someone removed from a group can still receive "group changed" signals for up to about an hour. They
  contain nothing, and the group's data is closed at once.
- We cannot fully hide whether an email address has an account: Supabase's sign-in service answers differently
  when somebody asks for a code with `create_user: false`. If the account exists, its owner gets a mail. Limits
  per user and per address make testing long lists slow.

## Tests that must exist
- Non-member cannot select any group data, and every write function refuses them.
- Nobody can insert, update or delete in a table directly, members included.
- Someone who was removed from a group reads and writes nothing in it.
- A member gets no email address, status or last-online time of another member.
- Admin role cannot select from expense tables, notes, receipts or comments.
- Each `admin-*` function returns 403 for a missing or wrong role and writes no data.
- Storage: nobody can make a link to a profile picture, store more than three or store a packed file. A stranger, a
  former member, somebody who declined and somebody without a sign-in cannot read, list, copy, replace or delete one.
- The nightly jobs delete only what their rules say, tested with moved dates.
- Storage: non-members cannot read a group's receipt files.
