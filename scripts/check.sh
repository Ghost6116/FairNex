#!/usr/bin/env bash
# Runs every quality check. Used by you, by the /check skill and by CI.
# Usage: bash scripts/check.sh [--no-db]
#   --no-db  skip the database tests (CI runs them in a separate job)

set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

RUN_DB=1
[ "${1:-}" = "--no-db" ] && RUN_DB=0
FAILED=()
WARNINGS=()

step() { printf '\n==> %s\n' "$*"; }

# 1. Dart and Flutter (only once phase 0 has created the workspace)
if [ ! -f pubspec.yaml ]; then
  echo "No root pubspec.yaml yet. Run /start-phase 0 in Claude Code to create the Flutter workspace."
else
  step "dart format (check only)"
  dart format --output=none --set-exit-if-changed apps packages || FAILED+=("format")

  for pkg in packages/expense_core packages/app_ui apps/user_app apps/admin_web; do
    [ -f "$pkg/pubspec.yaml" ] || continue

    step "analyze: $pkg"
    (cd "$pkg" && flutter analyze --fatal-infos) || FAILED+=("analyze $pkg")

    if [ -d "$pkg/test" ]; then
      step "test: $pkg"
      if [ "$pkg" = "packages/expense_core" ]; then
        (cd "$pkg" && dart test) || FAILED+=("test $pkg")
      else
        (cd "$pkg" && flutter test) || FAILED+=("test $pkg")
      fi
    fi
  done
fi

# 2. Database: migrations, RLS and privacy tests (pgTAP)
if [ "$RUN_DB" = 1 ] && [ -f supabase/config.toml ] && ls supabase/migrations/*.sql >/dev/null 2>&1; then
  if command -v supabase >/dev/null 2>&1 && supabase status >/dev/null 2>&1; then
    step "database tests"
    supabase test db || FAILED+=("database tests")
  else
    WARNINGS+=("Local Supabase is not running, so the RLS tests did not run. Start it with: supabase start")
  fi
fi

# 3. Summary
echo
for w in "${WARNINGS[@]+"${WARNINGS[@]}"}"; do echo "WARNING: $w"; done
if [ ${#FAILED[@]} -eq 0 ]; then
  echo "All checks passed."
else
  echo "FAILED: ${FAILED[*]}"
  exit 1
fi
