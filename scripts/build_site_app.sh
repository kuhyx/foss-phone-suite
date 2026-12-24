#!/bin/bash
# Builds the browser version of the app $SITE_NAME into build/site (~/src/utils/site_app).
set -euo pipefail
app=${SITE_NAME:?calculator, clock or recorder}
out=$(realpath "$(dirname "${BASH_SOURCE[0]}")/..")/build/site/$app

cd "$(dirname "${BASH_SOURCE[0]}")/../$app"
flutter pub get
flutter build web --release --csp --no-web-resources-cdn --no-source-maps --no-wasm-dry-run \
    --target site/main.dart --base-href "${SITE_BASE:-/apps/$app/}" --output "$out"
# --no-source-maps still ships flutter.js.map, and the publisher refuses maps.
find "$out" -name '*.map' -delete
