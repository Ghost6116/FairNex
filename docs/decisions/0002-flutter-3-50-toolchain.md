# 0002 — Flutter 3.50 toolchain, `material_ui` and pinned versions

Date: 2026-12-22 · Status: accepted · Adds to: 0001

## Context
Phase 0 creates the first code. Three things changed since the stack was chosen: Flutter 3.50 moved
Material out of the SDK, Supabase CLI 3 changed its config file and its default target, and CI used
"latest" versions, so the same commit could pass one day and fail the next.

## Decision
- **Material:** import `package:material_ui/material_ui.dart`. `package:flutter/material.dart` is
  deprecated in Flutter 3.50. Never mix the two, not even in tests: they define different classes with
  the same names.
- **Flutter is pinned** to an exact version (3.50.4) in the root `pubspec.yaml`. CI reads it from
  there. Raise it on purpose, in its own pull request.
- **Generated files are committed** (`*.g.dart`, `*.freezed.dart`, `app_localizations*.dart`), because
  the deploy workflow never runs the generators. `scripts/check.sh` fails when they are out of date.
- **Packages named in 0001's stack or needed by it:** `riverpod_generator`, `build_runner`,
  `json_serializable`, `intl` (used by Flutter's own translation generator) and `flutter_lints`.
- **`test` stays at `>=1.32.0 <1.33.0`** in expense_core: `flutter_test` 3.50.4 fits no other version,
  and the workspace has one shared lock file. Raise it together with Flutter.
- **Supabase CLI 3:** the config file is `supabase/config.jsonc`. Commands work on the local database
  unless they get `--remote=<project ref>`; only the deploy workflow uses that. The CLI prints a
  "Publishable" key instead of an anon key; our setting is still called `SUPABASE_ANON_KEY`.

## Alternatives considered
- **Keep the deprecated import**: works today, but every file would need changing later.
- **A version range for Flutter**: fewer edits, but CI and the owner's PC could disagree.
- **Generate code in CI**: a smaller repo, but slower builds and one more step that can fail a deploy.

## Consequences
- Raising Flutter means changing the root pubspec, the `test` range and the lock file together.
- Code samples and older packages that import `flutter/material.dart` need the import changed.
