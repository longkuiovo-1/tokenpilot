#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
dest="${1:-$PWD/build}"
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
mkdir -p "$dest" "$temp/TokenPilot.iconset"
app="$temp/TokenPilot.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$temp/cache}"
swiftc scripts/Icon.swift -o "$temp/icon"
"$temp/icon" "$temp/TokenPilot.iconset" "$app/Contents/Resources/TokenPilot.icns"
cp Resources/Info.plist "$app/Contents/"
swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" -parse-as-library -whole-module-optimization -O Sources/*.swift -o "$app/Contents/MacOS/TokenPilot"
codesign --force --sign - --identifier local.tokenpilot.mac "$app"
codesign --verify --strict "$app"
ditto --noextattr --norsrc "$app" "$dest/TokenPilot.app"
codesign --verify "$dest/TokenPilot.app"
echo "$dest/TokenPilot.app"
