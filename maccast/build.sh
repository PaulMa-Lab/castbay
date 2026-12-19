#!/bin/bash
set -eu
cd "$(dirname "$0")"
umask 077
for name in MacCast "MacCast Pair"; do
    app="out/$name.app"
    mkdir -p "$app/Contents/MacOS"
    if [[ "$name" == MacCast ]]; then
        cp Info.plist "$app/Contents/"
        /usr/bin/swiftc main.swift -o "$app/Contents/MacOS/MacCast"
    else
        cat > "$app/Contents/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.paulma-lab.maccast.pair</string>
<key>CFBundleExecutable</key><string>Pair</string>
<key>CFBundleName</key><string>MacCast Pair</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
</dict></plist>
PLIST
        /usr/bin/swiftc Pair.swift -o "$app/Contents/MacOS/Pair"
    fi
    /usr/bin/codesign --force --sign - "$app"
    /usr/bin/codesign --verify --strict "$app"
done
