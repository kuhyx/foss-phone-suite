#!/bin/bash
# Everything a change has to pass: format, analysis, tests, full coverage.
#   tool/check.sh [folder...]      everything when none is named
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
[[ $# -gt 0 ]] || set -- packages/suite_kit packages/suite_site camera recorder phone clock calculator files diagnostics

# The analysis and the tests take most of the time and do not need each other.
# The analysis gets a cache of its own: the one all projects share grows so big
# that reading it takes longer than the work it saves.
check() {
    local analysis failed=0 folder sources=()
    for folder in lib site test; do [[ ! -d $folder ]] || sources+=("$folder"); done
    flutter pub get >/dev/null
    dart format --output=none --set-exit-if-changed "${sources[@]}"
    analysis=$(mktemp)
    dart analyze --fatal-infos --cache="$PWD/build/analysis" "${sources[@]}" >"$analysis" 2>&1 &
    # packages/suite_site only talks to the browser, which a test does not have.
    if [[ -d test ]]; then
        dart "$root/tool/one_test.dart"
        flutter test --coverage --reporter=failures-only build/one_test.dart || failed=1
    fi
    wait $! || failed=1
    cat "$analysis"
    rm "$analysis"
    [[ $failed == 0 ]] || return 1
    [[ ! -d test ]] || dart "$root/tool/coverage.dart"
}

for app in "$@"; do
    echo "== $app"
    (cd "$app" && check)
done
