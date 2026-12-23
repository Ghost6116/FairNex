#!/usr/bin/env bash
# Checks in a few seconds that a browser splits an expense like a phone: runs the golden test as
# JavaScript in Node.js. The other tests run that way in scripts/check.sh.
# Usage: bash tool/check_web.sh

set -euo pipefail
cd "$(dirname "$0")/.."

# The test runner calls `dart compile js` and node itself. Without it, node ends with success before
# any test has run.
dart test -p node test/golden_test.dart
