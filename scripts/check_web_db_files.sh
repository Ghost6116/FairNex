#!/usr/bin/env bash
# Checks the two files with which the user app opens its database in a browser: they must be the official
# ones, and fit the packages in pubspec.lock. Otherwise the app may not start or lose data in a browser.
# Usage: bash scripts/check_web_db_files.sh
#
# After an update of drift or sqlite3 it says what to download. Then put the new version and hash into
# the list. GitHub shows the hash next to each file of a release. Both files are free to use and share: drift
# and sqlite3.dart have the MIT licence, SQLite is in the public domain.

set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

# package, version, file, SHA-256, release on GitHub
FILES="
sqlite3 3.9.3 sqlite3.wasm e7451780e78c56ff864fe9317a0fbcd6aeb2e8de3beba7f5efd963202f7ec3d9 simolus3/sqlite3.dart
drift 2.36.0 drift_worker.js cebb509de894b51b0d3afb424a4c7576de42f0b0929a2f9fa83711fc029ff46d simolus3/drift
"

locked_version() {
  awk -v package="  $1:" '
    $0 == package { found = 1; next }
    found && $1 == "version:" { gsub(/"/, "", $2); print $2; exit }
    found && /^  [^ ]/ { exit }
  ' pubspec.lock
}

# macOS has shasum instead of sha256sum.
hash_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum <"$1"; else shasum -a 256 <"$1"; fi | cut -d ' ' -f 1
}

PROBLEMS=0
while read -r package version file hash repo; do
  [ -n "$package" ] || continue
  path="apps/user_app/web/$file"
  locked=$(locked_version "$package")
  if [ "$locked" != "$version" ]; then
    echo "$path is for $package $version, but pubspec.lock has '$locked'."
    echo "  Replace it with https://github.com/$repo/releases/download/$package-$locked/$file"
    PROBLEMS=1
  elif [ ! -f "$path" ] || [ "$(hash_of "$path")" != "$hash" ]; then
    echo "$path is missing or not the official file."
    echo "  Get it from https://github.com/$repo/releases/download/$package-$version/$file"
    PROBLEMS=1
  fi
done <<<"$FILES"

[ "$PROBLEMS" = 0 ] && echo "Both files fit pubspec.lock."
exit "$PROBLEMS"
