#!/usr/bin/env bash
# PreToolUse hook for Edit and Write.
# Blocks Claude from editing secrets, signing keys, git internals, generated Dart files
# and database migrations that are already committed. Exit code 2 blocks the edit and
# sends the message on stderr back to Claude.

INPUT=$(cat)

FILE_PATH=$(echo "$INPUT" | jq -er '.tool_input.file_path // ""') || {
  echo "Blocked: can't read hook input (is jq installed?)" >&2
  exit 2
}

# Normalise Windows separators so the patterns below match.
FILE_PATH="${FILE_PATH//\\//}"
NAME="$(basename "$FILE_PATH")"

case "$NAME" in
  .env | .env.local | .env.production | key.properties | *.jks | *.keystore | *.p12 | *.mobileprovision | service-account*.json)
    echo "Blocked: $FILE_PATH holds secrets or signing keys. Ask the owner to edit it." >&2
    exit 2
    ;;
  *.g.dart | *.freezed.dart | app_localizations*.dart)
    echo "Blocked: $FILE_PATH is generated. Change the source (or the ARB file) and regenerate instead." >&2
    exit 2
    ;;
esac

case "$FILE_PATH" in
  */config/dev.json | */config/prod.json)
    echo "Blocked: $FILE_PATH is the owner's local config. Ask the owner to edit it." >&2
    exit 2
    ;;
  */.git/*)
    echo "Blocked: never edit files inside .git/." >&2
    exit 2
    ;;
  */supabase/migrations/*.sql)
    # A migration that is already committed is history: change the schema with a new migration.
    if [ -f "$FILE_PATH" ] && [ -n "$(git -C "$(dirname "$FILE_PATH")" log -1 --format=%H -- "$FILE_PATH" 2>/dev/null)" ]; then
      echo "Blocked: $FILE_PATH is a committed migration. Create a new one with /new-migration." >&2
      exit 2
    fi
    ;;
esac

exit 0
