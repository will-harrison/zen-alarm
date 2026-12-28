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
# The report service carries what testers send, so it counts here too.
# shortcut: it matches words, not meaning, so review still checks that the policy is true.
mapfile -t files < <(grep -E '^(ios|android|report-service)/' <<< "$changed")
if [ ${#files[@]} -gt 0 ]; then
  added=$(git diff --unified=0 HEAD^1 HEAD -- "${files[@]}" | grep -E '^\+([^+]|$)' || true)
  words='https?://|URLSession|URLRequest|NWConnection|UserDefaults|AppStorage|Codable|write\(to|UsageDescription|NSPrivacy|requestRecordPermission|Logger'
  words+='|SharedPreferences|HttpURLConnection|uses-permission|Log\.[a-z]\(|fetch\(|writeFile|console\.'
  if grep -qE "$words" <<< "$added" && ! grep -qx 'docs/PRIVACY.md' <<< "$changed" \
    && ! grep -qx 'Privacy: no change' <<< "$messages"; then
    echo "::error::This adds code that may keep or send data, but not docs/PRIVACY.md. Update it, or put 'Privacy: no change' on its own line in a commit message. See STANDARDS.md S12."
    status=1
  fi
fi
exit $status
