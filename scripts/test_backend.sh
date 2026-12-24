#!/usr/bin/env bash
# Tests the parts of the user app that talk to the server against the local Supabase: sign-in with real mails and
# codes, the sync, the API and the pictures.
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
