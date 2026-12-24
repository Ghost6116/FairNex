# user_app — Flutter for Android, iOS and web

Read `docs/ARCHITECTURE.md` before changing structure, `docs/SYNC_CONTRACT.md` before changing
`core/sync`, and `docs/diagrams/user_diagram.md` before changing navigation.

## Layout (lib/)
- `core/config` — APP_ENV, SUPABASE_URL, SUPABASE_ANON_KEY from `String.fromEnvironment`
- `core/backend` — creates the Supabase client
- `core/log` — the only place that writes to the console
- `core/router` — go_router; every screen has a path; invites at `/join/:inviteCode`
- `core/db` — Drift database (WebAssembly build on web)
- `core/sync` — outbox, push and pull, Realtime, sync status provider
- `core/l10n` — ARB files, and the language that the person chose
- `core/platform` — services for mobile-only features with web fallbacks
- `features/<feature>/{data,domain,presentation}` — auth, friends, groups, expenses, settle_up,
  activity, search, reports, account

## Rules
- Screens read and write Drift through repositories. Only `core/sync` talks to Supabase. Sign-in is the
  one exception: `features/auth/data` and `core/backend`.
- A page for signed-in people outside the tabs belongs into a `ProfileGate`. Without one it opens before the
  app knows whether the person has a profile, and it stays open when another tab signs in another person.
- Lists and questions without an address open on the root navigator (`showPageOrDialog`, `showPicker`,
  `showDialog`). Only there does "back" in the browser close them, and a change of the person too.
- A provider whose query the whole app needs reports an error to `currentDatabaseReadyProvider.notifier.fail`.
  Then "FairNex cannot start" appears with a way out, instead of a page that waits for ever.
- After an `await`, a page may be on its way out: still mounted, but closed. Check `ModalRoute.isCurrentOf`
  before you navigate. Never call `GoRouterState.of` there: it loops for ever.
- Log only through `core/log`: a fixed text and an error code. Never an error's own message: it can
  contain amounts, names and email addresses.
- Every split, balance and simplification goes through `expense_core`. No money maths in widgets.
- Shell (`AppScaffold` in app_ui): NavigationBar under 600 px, NavigationRail from 600 px, 264 px side
  panel from 1200 px. Check all three. Pages below a tab: `docs/ARCHITECTURE.md`, "Routes and sign-in".
- ML Kit OCR and the contacts picker are mobile-only; the web gets manual receipt items and invite
  links.
- `integration_test/` holds one test per path listed in `docs/diagrams/user_diagram.md`.
- The Dart package is `user_app`; the app id on Android and iOS is `com.fairnex.app`. The Android test version
  FairNex Beta is an app of its own, `com.fairnex.app.beta` (`docs/HOSTED_TEST_SETUP.md`).
- Keep the `Roboto` font entry in `pubspec.yaml`, and build the web app with `--no-web-resources-cdn`.
  Without them the web app downloads fonts and its drawing engine from Google.

## Commands
- Chrome: `flutter run -d chrome --web-port=3000 --dart-define-from-file=../../config/dev.json`
- Android: every command names the app, for example `flutter run --flavor store ...` or
  `flutter build apk --debug --flavor store`. The beta exists only as a release build with its own key.
- Android emulator with a local backend: set `SUPABASE_URL` to `http://10.0.2.2:54321`
- Pictures of the screens with the real fonts, to compare with the designs: set `USER_APP_PICTURES` to a
  folder outside the repo and run `flutter test test/welcome_pictures_test.dart`,
  `test/account_pictures_test.dart` or `test/message_pictures_test.dart`. New screens use
  `test/support/pictures.dart` in the same way.
- Tests: `flutter test` · end to end: `integration_test/`, from the last branch of phase 1 on
