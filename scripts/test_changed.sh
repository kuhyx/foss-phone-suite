#!/bin/bash
# Runs the tests of every app or package with a change since HEAD.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
apps=$({ git diff --name-only HEAD; git ls-files --others --exclude-standard; } \
    | grep -oE '^(camera|recorder|phone|clock|calculator|files|diagnostics|packages/suite_kit|packages/clear_focus)/' | sed 's,/$,,' | sort -u) || true
[[ -n $apps ]] || { echo "no app changed: nothing to test"; exit 0; }
for app in $apps; do (cd "$app" && flutter test --reporter=failures-only); done
