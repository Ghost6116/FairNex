#!/usr/bin/env bash
# Tests the sign-in and the sync of the user app against the local Supabase, with real mails and codes.
# Needs `supabase start`. Used by check.sh and by CI.
# It leaves made-up accounts in the local database: `supabase db reset` removes them.

set -euo pipefail
cd "$(dirname "$0")/.."

settings=$(supabase status -o json 2>/dev/null) || {
  echo "Local Supabase is not running. Start it with: supabase start --agent no > /dev/null"
  exit 1
}
# The public key of the local Supabase. It is not printed all the same.
key=$(jq -r .PUBLISHABLE_KEY <<<"$settings")
url=$(jq -r .API_URL <<<"$settings")

cd apps/user_app
flutter test --no-pub -j 1 test_backend \
  --dart-define=SUPABASE_URL="$url" --dart-define=SUPABASE_ANON_KEY="$key"
