#!/usr/bin/env bash
# PostToolUse hook for Edit and Write: formats a Dart file right after Claude changes it.
# It never blocks; if dart is missing it does nothing.

FILE_PATH=$(jq -r '.tool_input.file_path // ""' 2>/dev/null)
FILE_PATH="${FILE_PATH//\\//}"

case "$FILE_PATH" in
  *.g.dart | *.freezed.dart) exit 0 ;;
  *.dart)
    if command -v dart >/dev/null 2>&1; then
      dart format "$FILE_PATH" >/dev/null 2>&1
    fi
    ;;
esac

exit 0
