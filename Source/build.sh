#!/bin/zsh
set -eu
cd "${0:A:h}"
app="../WheelDPI.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
swiftc -target arm64-apple-macosx13.0 -O -module-cache-path "${TMPDIR:-/tmp}/wheel-dpi-modules" Mouse.swift main.swift -o "$app/Contents/MacOS/WheelDPI"
codesign --force --sign - "$app"
touch "$app"
swiftc -target arm64-apple-macosx13.0 -O -module-cache-path "${TMPDIR:-/tmp}/wheel-dpi-modules" Mouse.swift Terminal.swift -o ../wheel-dpi
