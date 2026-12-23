# user_app — Flutter for Android, iOS and web

Read `docs/ARCHITECTURE.md` before changing structure, and `docs/diagrams/user_diagram.md`
before changing navigation.

## Layout (lib/)
- `core/config` — APP_ENV, SUPABASE_URL, SUPABASE_ANON_KEY from `String.fromEnvironment`
- `core/router` — go_router; every screen has a path; invites at `/join/:inviteCode`
- `core/db` — Drift database (WebAssembly build on web)
- `core/sync` — outbox, push and pull, Realtime, sync status provider
- `core/l10n` — ARB files
- `core/platform` — services for mobile-only features with web fallbacks
- `features/<feature>/{data,domain,presentation}` — auth, friends, groups, expenses, settle_up,
  activity, search, reports, account

## Rules
- Screens read and write Drift through repositories. Only `core/sync` talks to Supabase.
- Every split, balance and simplification goes through `expense_core`. No money maths in widgets.
- Shell (`AppScaffold` in app_ui): NavigationBar under 600 px, NavigationRail from 600 px, 264 px side
  panel from 1200 px. Check all three.
- ML Kit OCR and the contacts picker are mobile-only; the web gets manual receipt items and invite
  links.
- `integration_test/` holds one test per path listed in `docs/diagrams/user_diagram.md`.
- The Dart package is `user_app`; the app id on Android and iOS is `com.fairnex.app`. The Android test version
  FairNex Beta is an app of its own, `com.fairnex.app.beta` (`docs/HOSTED_TEST_SETUP.md`).
- Keep the `Roboto` font entry in `pubspec.yaml`, and build the web app with `--no-web-resources-cdn`.
  Without them the web app downloads fonts and its drawing engine from Google.

## Commands
- Chrome: `flutter run -d chrome --dart-define-from-file=../../config/dev.json`
- Android: every command names the app, for example `flutter run --flavor store ...` or
  `flutter build apk --debug --flavor store`. The beta exists only as a release build with its own key.
- Android emulator with a local backend: set `SUPABASE_URL` to `http://10.0.2.2:54321`
- Tests: `flutter test` · end to end: `flutter test integration_test`
