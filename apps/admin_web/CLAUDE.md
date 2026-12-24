# admin_web — Flutter web app for admins

Read `docs/diagrams/admin_diagram.md` and `docs/SECURITY_AND_PRIVACY.md` before any change.

## Rules
- Web only. No Drift, no offline mode, no direct table queries.
- Every data call is an `admin-*` Edge Function. The server re-checks the role and writes
  `admin_audit_log`; the app's own route guards are a convenience, not the protection.
- On start, call `admin-me` to get the role; hide modules the role cannot use and guard routes.
- Never request or display expense amounts, descriptions, notes, receipts or comments. Reported
  content appears only as the report's snapshot.
- Sign-in requires MFA (Supabase Auth TOTP). Sign out after a period of inactivity.
- Modules: overview, cost monitor, users, reports and moderation, announcements, app config,
  sync and FX health, support inbox, audit log.
- Desktop-first layout; must still work at 1024 px wide.
- Keep the `Roboto` font entry in `pubspec.yaml`, and build with `--no-web-resources-cdn`. Without them
  the web app downloads fonts and its drawing engine from Google.

## Commands
- `flutter run -d chrome --web-port=3001 --dart-define-from-file=../../config/dev.json`
- Tests: `flutter test`
