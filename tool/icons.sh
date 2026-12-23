#!/bin/bash
# Draws the launcher icon of each app from its lines in icons/<app>.svg.
#   tool/icons.sh [app...]      every app when none is named
set -euo pipefail
cd "$(dirname "$0")/.."

draw() { # <app> <out.png> <background>
    rsvg-convert -w 1024 -h 1024 -o "$2" <<SVG
<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024">$3
<g fill="none" stroke="#B8862E" stroke-width="96" stroke-linecap="round" stroke-linejoin="round" transform="translate(128,128) scale(0.75)">$(<"icons/$1.svg")</g></svg>
SVG
}

[[ $# -gt 0 ]] || set -- camera recorder phone clock calculator files
for app in "$@"; do
    out="$app/assets/icon"
    mkdir -p "$out"
    draw "$app" "$out/icon.png" '<rect width="1024" height="1024" fill="#211D1B"/>'
    draw "$app" "$out/icon_foreground.png" ''
    cp "$out/icon_foreground.png" "$out/icon_monochrome.png"
    (cd "$app" && dart run flutter_launcher_icons >/dev/null)
done
