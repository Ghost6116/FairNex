# Phase 0 — Setup (week 1)

Goal: a workspace that builds, analyzes, tests and runs CI, with no features yet.

## Read first
- CLAUDE.md, docs/ARCHITECTURE.md, docs/decisions/0001-stack.md

## Tasks
- [ ] Check the current Flutter and Dart docs for pub workspaces, then create the root
      `pubspec.yaml` as a workspace listing `apps/user_app`, `apps/admin_web`,
      `packages/expense_core`, `packages/app_ui`. Each member gets `resolution: workspace`.
- [ ] Create the apps inside the existing folders (keep each folder's CLAUDE.md):
      `flutter create --org <org id from MEMORY.md> --platforms=android,ios,web apps/user_app`
      and `flutter create --platforms=web apps/admin_web`.
- [ ] Create the packages: `dart create -t package --force packages/expense_core` (pure Dart,
      dev dependency `test`) and `flutter create -t package packages/app_ui`.
- [ ] Root `analysis_options.yaml` with strict settings (strict casts, inference and raw types,
      plus a strict lint set); every package includes it.
- [ ] app_ui: Material 3 theme from one seed colour, light and dark; spacing, radius and type
      tokens; an `AppScaffold` with the responsive shell (NavigationBar under 600 px wide,
      NavigationRail above).
- [ ] user_app: Riverpod `ProviderScope`; go_router with the four Home tabs (Groups, Friends,
      Activity, Account) as placeholder screens; path URL strategy on web; config read with
      `String.fromEnvironment`; localisation set up with an English ARB file.
- [ ] admin_web: go_router with a sign-in placeholder and an empty dashboard; same config reading.
- [ ] expense_core: a `Money` type and one passing test.
- [ ] `supabase init` at the repo root (keep the existing files in `supabase/`); `supabase start`
      works; first migration `init` that only enables needed extensions.
- [ ] `bash scripts/check.sh` passes; open a pull request and get CI green.
- [ ] Update README quick start if any command changed; run `/update-memory`.

## Gate
- CI is green on a pull request.
- `flutter build web` succeeds for both apps; `flutter build apk --debug` succeeds for user_app.

## Not in this phase
Any feature, any real table, any real screen.
