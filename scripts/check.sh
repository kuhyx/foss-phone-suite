#!/bin/bash
# Format check, analysis, tests and the 100 % line coverage gate.
# Usage: scripts/check.sh [package dir ...]   (default: all of them)
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
packages=("$@")
((${#packages[@]})) || packages=(packages/suite_kit calculator files recorder clock camera phone)
for package in "${packages[@]}"; do
    echo "== ${package}"
    (
        cd "${package}"
        flutter pub get >/dev/null
        dart format --output=none --set-exit-if-changed lib test
        flutter analyze --no-pub
        rm -rf coverage
        flutter test --no-pub --coverage --concurrency=2 --reporter=failures-only
    )
    python3 scripts/check_coverage.py "${package}"
done
