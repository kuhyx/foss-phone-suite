#!/bin/bash

# Builds the relay for Android: build.sh OUTPUT.aar
# Gradle calls it (android/app/build.gradle.kts). Needs Go and an Android NDK.

set -euo pipefail

out=$(realpath -m "$1")
cd "$(dirname "$0")"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/sdk/foss-android-sdk}"
if [[ -z ${ANDROID_NDK_HOME:-} ]]; then
    # The newest one that is complete: gomobile links against libandroid.
    found=$(find "$ANDROID_HOME/ndk" -path '*/aarch64-linux-android/31/libandroid.so' | sort -V | tail -1)
    [[ -n $found ]] || { echo "relay: no Android NDK with libandroid.so in $ANDROID_HOME/ndk" >&2; exit 1; }
    export ANDROID_NDK_HOME=${found%%/toolchains/*}
fi

# The versions of both tools are pinned in go.mod.
tools=$(realpath -m ../build/relay-tools)
mkdir -p "$tools" "$(dirname "$out")"
GOBIN=$tools go install golang.org/x/mobile/cmd/gomobile golang.org/x/mobile/cmd/gobind
PATH=$tools:$PATH gomobile bind -target=android/arm64,android/amd64 -androidapi 31 \
    -javapkg=com.kuhy.phone -trimpath -ldflags='-s -w -extldflags=-Wl,-z,max-page-size=16384' -o "$out" .
