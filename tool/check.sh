#!/bin/bash
# Everything a change has to pass: format, analysis, tests, full coverage.
#   tool/check.sh [folder...]      everything when none is named
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
[[ $# -gt 0 ]] || set -- packages/suite_kit camera recorder phone clock calculator files diagnostics

# The analysis and the tests take most of the time and do not need each other.
# The analysis gets a cache of its own: the one all projects share grows so big
# that reading it takes longer than the work it saves.
check() {
    local analysis failed=0
    flutter pub get >/dev/null
    dart format --output=none --set-exit-if-changed lib test
    analysis=$(mktemp)
    dart analyze --fatal-infos --cache="$PWD/build/analysis" lib test >"$analysis" 2>&1 &
    dart "$root/tool/one_test.dart"
    flutter test --coverage --reporter=failures-only build/one_test.dart || failed=1
    wait $! || failed=1
    cat "$analysis"
    rm "$analysis"
    [[ $failed == 0 ]] || return 1
    dart "$root/tool/coverage.dart"
}

for app in "$@"; do
    echo "== $app"
    (cd "$app" && check)
done
