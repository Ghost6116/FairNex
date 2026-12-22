#!/usr/bin/env bash
# One-time setup: checks your tools, makes scripts executable, creates local config files,
# and installs packages once the Flutter workspace exists.

set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

chmod +x scripts/*.sh .claude/hooks/*.sh

missing=()
for tool in git flutter dart jq supabase docker; do
  command -v "$tool" >/dev/null 2>&1 || missing+=("$tool")
done
if [ ${#missing[@]} -gt 0 ]; then
  echo "Missing tools: ${missing[*]}  (see README.md > Prerequisites)"
else
  echo "All tools found."
fi

if [ ! -f config/dev.json ]; then
  cp config/dev.example.json config/dev.json
  echo "Created config/dev.json. After 'supabase start', paste the anon key into it."
fi

if [ ! -f .env ]; then
  cp .env.example .env
  echo "Created .env. Fill it in before your first deploy."
fi

if [ -f pubspec.yaml ]; then
  flutter pub get
else
  echo "Flutter workspace not created yet. Open Claude Code and run /start-phase 0."
fi
