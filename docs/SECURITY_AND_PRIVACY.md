# Security and privacy

The promise: people's spending is private. Only the members of a group see its expenses. The admin
app never shows them, only a copy of text that someone reported.

The limit: expenses are not end-to-end encrypted. Whoever can open the Supabase project (dashboard,
database password or service-role key) can read them, and so can the hosting provider. So never
promise in public that the people running the app cannot read them.

## Users and groups
- Row Level Security on every table. A user reaches only groups they belong to, checked by the
  `security definer` helper `is_group_member(group_id)`.
- Placeholder members have no login; they cannot be used to read anything.
- Settlements and audit logs are append-only (no update or delete policies).
- Storage buckets for receipts and avatars use policies that mirror the group rules; files are
  private and served through short-lived signed URLs.

## Admins
See `docs/diagrams/admin_diagram.md`.
- Roles live in `admin_users`: super_admin, support, viewer.
- The admin app signs in with Supabase Auth and must use MFA (TOTP).
- Admins have no direct table access. Every action is an `admin-*` Edge Function that:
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
- The service-role key lives only in Supabase. Third-party keys live only in Supabase secrets and
  GitHub secrets.
- `.env`, `config/dev.json`, keystores and `key.properties` are git-ignored, and Claude Code is
  blocked from reading or editing them (`.claude/settings.json`, `.claude/hooks/`).

## Abuse and limits
- Rate limits on Edge Functions that send email or push, on invites, and on all admin functions.
- Size limits: photos compressed to about 200 KB and capped per user; text fields have lengths.
- Repeated failed admin sign-ins raise an alert.

## Logging
- No email addresses, tokens or expense content in logs.
- Crash reporting is opt-in and strips personal data.

## User rights
- Export all my data (JSON and CSV) from Account.
- Delete my account: profile anonymised, personal fields removed; shared expenses stay for the
  other members with the name shown as "Deleted user".

## Tests that must exist
- Non-member cannot select, insert, update or delete any group data.
- Admin role cannot select from expense tables, notes, receipts or comments.
- Each `admin-*` function returns 403 for a missing or wrong role and writes no data.
- Storage: non-members cannot read a group's receipt files.
