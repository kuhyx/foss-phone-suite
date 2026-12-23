#!/bin/bash
# Everything a change has to pass: format, analysis, tests, full coverage.
#   tool/check.sh [app...]      every app when none is named
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $# -gt 0 ]] || set -- camera recorder phone clock calculator files
for app in "$@"; do
    echo "== $app"
    (
        cd "$app"
        flutter pub get >/dev/null
        dart format --output=none --set-exit-if-changed lib test
        flutter analyze
        flutter test --coverage --reporter=failures-only
        dart run ../tool/coverage.dart
    )
done
