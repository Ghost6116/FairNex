#!/usr/bin/env bash
# Runs every quality check. Used by you, by the /check skill and by CI.
# Usage: bash scripts/check.sh [--no-db]
#   --no-db  skip the database tests (CI runs them in a separate job)
#
# Checks that do not depend on each other run at the same time; their output is printed in order.

set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

RUN_DB=1
[ "${1:-}" = "--no-db" ] && RUN_DB=0
FAILED=()
WARNINGS=()
NAMES=()
PIDS=()
LOGS=$(mktemp -d)
trap 'rm -r "$LOGS"' EXIT

# start <name> <command...>: runs a check in the background.
start() {
  local name=$1
  shift
  "$@" >"$LOGS/${#NAMES[@]}" 2>&1 &
  PIDS+=($!)
  NAMES+=("$name")
}

# Waits for every started check, prints its output and remembers the ones that failed.
finish_all() {
  local i
  for i in "${!NAMES[@]}"; do
    wait "${PIDS[$i]}" || FAILED+=("${NAMES[$i]}")
    printf '\n==> %s\n' "${NAMES[$i]}"
    cat "$LOGS/$i"
  done
}

# Lists the committed files that `flutter pub get` writes, each with a checksum.
pub_outputs() {
  git ls-files -z --cached --others --exclude-standard -- pubspec.lock '*app_localizations*.dart' |
    xargs -0 -r cksum 2>/dev/null | sort
  return 0 # a missing file is fine here: it shows up as changed
}

check_format() {
  # Generated files are skipped: build_runner formats them with its own version of the formatter.
  git ls-files -z --cached --others --exclude-standard -- '*.dart' \
    ':(exclude)*.g.dart' ':(exclude)*.freezed.dart' ':(exclude)*app_localizations*.dart' |
    while IFS= read -r -d '' file; do
      if [ -f "$file" ]; then printf '%s\0' "$file"; fi
    done |
    # In batches: on Windows a command line may have at most 8,191 characters.
    xargs -0 -r -s 7000 dart format --output=none --set-exit-if-changed
}

check_generated() {
  cd "$1" && dart run build_runner build --only-check && return
  echo "Out of date. Run 'dart run build_runner build' in $1."
  return 1
}

# This repo is public. Lists only the file names, so that a found key does not end up in a CI log.
# The patterns: Supabase secret keys, Supabase access tokens, the older keys and tokens (JWT), and private
# age keys.
check_secrets() {
  local files
  files=$(git grep -lIE --untracked \
    -e 'sb_secret_[A-Za-z0-9_-]{16,}' \
    -e 'sbp_[A-Za-z0-9_]{20,}' \
    -e 'eyJ[A-Za-z0-9_-]{20,}\.eyJ[A-Za-z0-9_-]{20,}' \
    -e 'AGE-SECRET-KEY-[A-Z0-9-]{20,}')
  case $? in
    1) echo "No secret key found." ;;
    0) printf 'Contains a secret key: %s\n' "$files"; return 1 ;;
    *) echo "The search itself failed."; return 1 ;;
  esac
}

check_translations() {
  # Flutter lists missing translations in this file and silently shows English for them.
  jq -e 'length == 0' "$1/untranslated_messages.json" >/dev/null && echo "Nothing missing." && return
  jq . "$1/untranslated_messages.json"
  return 1
}

# Tests expense_core and fails unless every line is covered. Lists the lines that are not.
check_money() {
  cd packages/expense_core || return 1
  rm -f coverage/lcov.info
  # The coverage report leaves out files that no test loads, so load every file.
  local load_all=.dart_tool/load_all_test.dart
  git ls-files -z --cached --others --exclude-standard -- 'lib/*.dart' | xargs -0 grep -L '^part of ' |
    sed "s|^lib/\(.*\)|import 'package:expense_core/\1';|" >"$load_all"
  echo 'void main() {}' >>"$load_all"
  dart test test "$load_all" --coverage-path=coverage/lcov.info --coverage-package='^expense_core$' || return 1
  awk '
    /^SF:/ { file = substr($0, 4) }
    /^DA:/ { split(substr($0, 4), d, ","); total++
             if (d[2] + 0 == 0) { missed++; print "not covered: " file ":" d[1] } }
    END { printf "%d of %d lines covered\n", total - missed, total
          exit (total == 0 || missed > 0) }
  ' coverage/lcov.info
}

# In a browser an int is a JavaScript number, so the money tests also run as JavaScript.
check_money_js() { cd packages/expense_core && dart test -p node; }

# Four files at a time per package: more would need more memory than a normal laptop has free.
check_flutter_tests() { (cd "$1" && flutter test --no-pub --concurrency=4); }

# The second one tests the sign-in against the local Supabase. It waits for the first: both use the same
# build folder.
check_user_app_and_backend() { check_flutter_tests apps/user_app && bash scripts/test_backend.sh; }

# One after the other: the tests add pgTAP for a moment, and the lint would read that too.
check_database() {
  supabase test db || return 1
  supabase db lint --schema public,api,private --level warning --fail-on error || return 1
  supabase db advisors --type security --fail-on warn
}

has_local_supabase() {
  [ "$RUN_DB" = 1 ] && command -v supabase >/dev/null 2>&1 && supabase status >/dev/null 2>&1
}
HAS_SUPABASE=0
has_local_supabase && HAS_SUPABASE=1

start "secret keys" check_secrets

# 1. Dart and Flutter
pub_outputs >"$LOGS/before"
if [ ! -f pubspec.yaml ]; then
  FAILED+=("root pubspec.yaml is missing")
# Once, up front: it also regenerates translations, and parallel checks must not do it themselves.
elif ! flutter pub get >"$LOGS/pub" 2>&1; then
  cat "$LOGS/pub"
  FAILED+=("flutter pub get")
else
  pub_outputs >"$LOGS/after"
  while read -r _ _ file; do
    FAILED+=("$file was out of date. It is updated now: commit it")
  done < <(comm -13 "$LOGS/before" "$LOGS/after")

  start "format" check_format
  start "web database files" bash scripts/check_web_db_files.sh
  start "analyze" dart analyze --fatal-infos packages apps

  for pkg in packages/expense_core packages/app_ui apps/user_app apps/admin_web; do
    [ -f "$pkg/pubspec.yaml" ] || continue

    if [ ! -d "$pkg/test" ]; then
      FAILED+=("no tests in $pkg")
    elif [ "$pkg" = packages/expense_core ]; then
      start "test and coverage: $pkg" check_money
      if command -v node >/dev/null 2>&1; then
        start "test as JavaScript: $pkg" check_money_js
      elif [ -n "${CI:-}" ]; then
        FAILED+=("Node.js is missing, so the money tests did not run as JavaScript")
      else
        WARNINGS+=("Node.js is not installed, so the money tests did not run as JavaScript.")
      fi
    elif [ "$pkg" = apps/user_app ] && [ "$HAS_SUPABASE" = 1 ]; then
      start "test: $pkg, also with the local Supabase" check_user_app_and_backend
    else
      start "test: $pkg" check_flutter_tests "$pkg"
    fi
    if grep -q '^  build_runner:' "$pkg/pubspec.yaml"; then
      start "generated code: $pkg" check_generated "$pkg"
    fi
    if [ -f "$pkg/l10n.yaml" ]; then
      start "translations: $pkg" check_translations "$pkg"
    fi
  done
fi

# 2. Database: migrations, RLS and privacy tests (pgTAP), then Supabase's own lint and security checks
if [ "$RUN_DB" = 1 ] && ls supabase/migrations/*.sql >/dev/null 2>&1; then
  if [ ! -f supabase/config.jsonc ] && [ ! -f supabase/config.json ] && [ ! -f supabase/config.toml ]; then
    FAILED+=("there are migrations but no Supabase config file")
  elif [ "$HAS_SUPABASE" = 1 ]; then
    start "database tests" check_database
  else
    WARNINGS+=("Local Supabase is not running, so the RLS and backend tests did not run. Start it with: supabase start")
  fi
fi

finish_all

# 3. Summary
echo
for w in "${WARNINGS[@]+"${WARNINGS[@]}"}"; do echo "WARNING: $w"; done
if [ ${#FAILED[@]} -gt 0 ]; then
  printf 'FAILED: %s\n' "${FAILED[@]}"
  exit 1
elif [ ${#WARNINGS[@]} -gt 0 ]; then
  echo "The checks that ran passed, but some were skipped (see the warnings above)."
elif [ "$RUN_DB" = 0 ]; then
  echo "All checks passed (database tests not included)."
else
  echo "All checks passed."
fi
