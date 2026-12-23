#!/bin/bash
# Everything a change has to pass: format, analysis, tests, full coverage.
#   tool/check.sh [folder...]      everything when none is named
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
[[ $# -gt 0 ]] || set -- packages/suite_kit camera recorder phone clock calculator files
for app in "$@"; do
    echo "== $app"
    (
        cd "$app"
        flutter pub get >/dev/null
        dart format --output=none --set-exit-if-changed lib test
        flutter analyze
        flutter test --coverage --reporter=failures-only
        dart run "$root/tool/coverage.dart"
    )
done
