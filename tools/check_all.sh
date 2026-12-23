#!/usr/bin/env bash
# Runs every check the project relies on and prints the real result of each. Exit code is non-zero if any fails.
# Usage (from the repository root):  bash tools/check_all.sh
# Optional: SKIP_GRADLE=1 skips the (slow) Android JVM tests.
set -u
cd "$(dirname "$0")/.."

failures=0
results=()

run() {
  local name="$1"; shift
  echo
  echo "=== $name"
  if "$@"; then
    results+=("PASS  $name")
  else
    results+=("FAIL  $name")
    failures=$((failures + 1))
  fi
}

NEW_DIRS="lib/core/api lib/feature/accounts lib/feature/closeday lib/feature/capaian test/closeday lib/feature/autocapture lib/feature/sync test/accounts test/api test/autocapture test/sync"

run "format (new code)"      dart format --output=none --set-exit-if-changed $NEW_DIRS
run "analyze (new code)"     flutter analyze $NEW_DIRS
run "analyze (whole project, informational)" flutter analyze --no-fatal-infos --no-fatal-warnings
run "flutter test"           flutter test
if [ "${SKIP_GRADLE:-0}" != "1" ]; then
  run "android JVM tests"    bash -c 'cd android && ./gradlew :app:testDebugUnitTest --rerun-tasks'
fi
run "database tests (disposable Postgres)" bash -c 'cd supabase/tests && npm test'

echo
echo "=============== summary"
printf '%s\n' "${results[@]}"
if [ "$failures" -ne 0 ]; then
  echo "$failures check(s) failed"
  exit 1
fi
echo "all checks passed"
