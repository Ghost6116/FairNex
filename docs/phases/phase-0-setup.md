# Phase 0 — Setup (week 1)

Goal: a workspace that builds, analyzes, tests and runs CI, with no features yet.

## Read first
- CLAUDE.md, docs/ARCHITECTURE.md, docs/DESIGN.md, docs/decisions/0001 to 0003

## Tasks
- [x] Check the current Flutter and Dart docs for pub workspaces, then create the root
      `pubspec.yaml` as a workspace listing `apps/user_app`, `apps/admin_web`,
      `packages/expense_core`, `packages/app_ui`. Each member gets `resolution: workspace`.
- [x] Create the apps inside the existing folders (keep each folder's CLAUDE.md):
      `flutter create --no-pub --empty --org com.fairnex --project-name app
      --platforms=android,ios,web apps/user_app` (this gives the app id `com.fairnex.app`), then
      rename the Dart package to `user_app` in its pubspec; and `flutter create --no-pub --empty
      --org com.fairnex --project-name admin_web --platforms=web apps/admin_web`.
- [x] Create the packages: `dart create --no-pub -t package --force packages/expense_core` (pure
      Dart, dev dependency `test`; run it once only, `--force` overwrites) and
      `flutter create --no-pub -t package packages/app_ui`.
- [x] Root `analysis_options.yaml` with strict settings (strict casts, inference and raw types,
      plus a strict lint set); every package includes it.
- [x] app_ui: Material 3 theme with the exact colours, type, spacing and radii from
      `docs/design/tokens.json`, light and dark, and the bundled font; an `AppScaffold` with the
      responsive shell (NavigationBar under 600 px, NavigationRail from 600 px, 264 px side panel
      from 1200 px).
- [x] user_app: Riverpod `ProviderScope`; go_router with the four Home tabs (Groups, Friends,
      Activity, Account) as placeholder screens; path URL strategy on web; config read with
      `String.fromEnvironment`; localisation set up with English and German ARB files.
- [x] admin_web: go_router with a sign-in placeholder and an empty dashboard; same config reading.
- [x] expense_core: a `Money` type and one passing test.
- [x] `supabase init` at the repo root (keep the existing files in `supabase/`); `supabase start`
      works; first migration `init` that only enables needed extensions.
- [ ] `bash scripts/check.sh` passes; open a pull request and get CI green.
- [x] Update README quick start if any command changed; run `/update-memory`.

## Gate
- CI is green on a pull request.
- `flutter build web` succeeds for both apps; `flutter build apk --debug` succeeds for user_app.
- iOS cannot be built on Windows: its files are only checked, and the gate report says so.

## Not in this phase
Any feature, any real table, any real screen.
