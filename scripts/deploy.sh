#!/bin/bash

# ============================================================================
# Put the suite's apps on kuhy's app store; the phone installs them from there.
#
#   scripts/deploy.sh [app...]      every app when none is named
#
# Never uninstalls or clears data. Stops at the first app that fails.
# ============================================================================

set -euo pipefail

readonly REPO="${FOSS_PHONE_SUITE_REPO:-$HOME/src/foss-phone-suite}"
readonly SHARED_KEY="${SHARED_KEY_PROPS:-$HOME/.android/release/key.properties}"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/sdk/foss-android-sdk}"

cd "$REPO"
[[ $# -gt 0 ]] || set -- camera recorder phone clock calculator files diagnostics
for app in "$@"; do
    if [[ ! -e $app/android/key.properties ]]; then
        [[ -f $SHARED_KEY ]] || { echo "deploy: no signing key at $SHARED_KEY" >&2; exit 1; }
        ln -s "$SHARED_KEY" "$app/android/key.properties"
    fi
    bash "$HOME/.claude/scripts/phone_deploy.sh" "$REPO/$app" --release
    echo "deploy: the app store has $app $(git rev-parse --short HEAD)"
done
