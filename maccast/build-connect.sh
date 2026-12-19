#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="out/connect/MacCast.app"
mkdir -p "$app/Contents/MacOS"
mkdir -p "$app/Contents/Resources" out/MacCast.iconset
for size in 16 32 128 256 512; do
    for factor in 1 2; do
        suffix=""
        if [ "$factor" = 2 ]; then suffix="@2x"; fi
        pixels=$((size * factor))
        sips -z "$pixels" "$pixels" ../branding/castbay-signal-final/app-icon-dark.png --out "out/MacCast.iconset/icon_${size}x${size}${suffix}.png" >/dev/null
    done
done
iconutil -c icns out/MacCast.iconset -o "$app/Contents/Resources/MacCast.icns"
cp Info.plist "$app/Contents/"
export CLANG_MODULE_CACHE_PATH="$PWD/out/clang"
swiftc -target arm64-apple-macos15.0 "$@" main.swift Server.swift Controller.swift -o "$app/Contents/MacOS/MacCast"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
