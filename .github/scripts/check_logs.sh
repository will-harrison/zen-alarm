#!/usr/bin/env bash
# Run on a pull request's merge commit: HEAD^1 is main, HEAD^2 is the pull request.
set -euo pipefail

changed=$(git diff --name-only HEAD^1 HEAD)
messages=$(git log --format=%B HEAD^1..HEAD^2)
status=0
if grep -qE '^(ios|android)/' <<< "$changed"; then
  if ! grep -qx 'docs/CHANGELOG.md' <<< "$changed"; then
    echo "::error::This changes the app but not docs/CHANGELOG.md. See 'Logs' in AGENTS.md."
    status=1
  fi
  if ! grep -qx 'docs/BUILD_NOTES.md' <<< "$changed" && ! grep -qx 'Testers: no change' <<< "$messages"; then
    echo "::error::This changes the app but not docs/BUILD_NOTES.md. Update it, or put 'Testers: no change' on its own line in a commit message."
    status=1
  fi
fi
exit $status
