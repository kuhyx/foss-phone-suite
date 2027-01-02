#!/bin/bash
# Everything a change has to pass: format, analysis, tests, full coverage.
#   tool/check.sh [folder...]      everything when none is named
#   tool/check.sh phone:sms        only the tests and the coverage of the part "sms" in phone/parts.txt
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
[[ $# -gt 0 ]] || set -- packages/clear_focus packages/suite_kit packages/suite_site packages/hidden_screen camera recorder phone clock calculator files diagnostics

# Exit 75 is no result: the PC's build queue was busy and the command has not run. Ask again until it has.
queued() {
    local rc
    while :; do
        rc=0
        "$@" || rc=$?
        [[ $rc == 75 ]] || return "$rc"
    done
}

# The analysis and the tests take most of the time and do not need each other.
# The analysis gets a cache of its own: the one all projects share grows so big
# that reading it takes longer than the work it saves.
check() {
    local part=$1 analysis failed=0 folder sources=() cache=(--cache="$PWD/build/analysis")
    for folder in lib site test; do [[ ! -d $folder ]] || sources+=("$folder"); done
    # Without --offline it asks for newer versions of every package first.
    flutter pub get --offline >/dev/null 2>&1 || flutter pub get >/dev/null
    analysis=$(mktemp)
    # Of an app in parts, the last part does it for all of them.
    if [[ -z $part || $part == rest ]]; then
        dart format --output=none --set-exit-if-changed "${sources[@]}"
        dart analyze --fatal-infos "${cache[@]}" "${sources[@]}" >"$analysis" 2>&1 &
    else
        true &
    fi
    # packages/suite_site only talks to the browser, which a test does not have.
    if [[ -d test ]]; then
        dart "$root/tool/one_test.dart" "$part"
        queued flutter test --no-pub --coverage --concurrency=2 --reporter=failures-only build/one_test/*.dart || failed=1
    fi
    wait $! || failed=1
    # The part of an app that runs on the computer.
    [[ ! -d pc ]] || queued python3 -m unittest discover -s pc || failed=1
    # The part of the phone app that is written in Go.
    [[ ! -d relay || -n $part && $part != rest ]] || (cd relay && test -z "$(gofmt -l .)" && queued go vet ./... && queued go test ./...) || failed=1
    cat "$analysis"
    rm "$analysis"
    [[ $failed == 0 ]] || return 1
    [[ ! -d test ]] || dart "$root/tool/coverage.dart" "$part"
}

for app in "$@"; do
    echo "== $app"
    [[ $app == *:* ]] && part=${app#*:} || part=
    (cd "${app%%:*}" && check "$part")
done
