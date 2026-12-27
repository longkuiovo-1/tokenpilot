#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
hook_only=false
if [[ "${1:-}" == "--hook-only" ]]; then hook_only=true; shift; fi
dest="${1:-$PWD/build}"
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
mkdir -p "$dest" "$temp/TokenPilot.iconset"
app="$temp/TokenPilot.app"
mkdir -p "$app/Contents/Helpers" "$app/Contents/MacOS" "$app/Contents/Resources"
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$temp/cache}"
swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" -O Sources/Shared/*.swift Sources/{Service,Optimizer}.swift Sources/Hook/*.swift -o "$app/Contents/Helpers/tokenpilot-hook"
codesign --force --sign - --identifier local.tokenpilot.mac.hook "$app/Contents/Helpers/tokenpilot-hook"
if "$hook_only"; then
  ditto --noextattr --norsrc "$app/Contents/Helpers/tokenpilot-hook" "$dest/tokenpilot-hook"
  codesign --verify "$dest/tokenpilot-hook"
  echo "$dest/tokenpilot-hook"
  exit 0
fi
swiftc scripts/Icon.swift -o "$temp/icon"
"$temp/icon" "$temp/TokenPilot.iconset" "$app/Contents/Resources/TokenPilot.icns"
cp Resources/Info.plist "$app/Contents/"
cp Resources/Codex.command "$app/Contents/Resources/"
swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" -parse-as-library -whole-module-optimization -O Sources/Shared/*.swift Sources/*.swift -o "$app/Contents/MacOS/TokenPilot"
codesign --force --sign - --identifier local.tokenpilot.mac "$app"
codesign --verify --strict "$app"
ditto --noextattr --norsrc "$app" "$dest/TokenPilot.app"
codesign --verify "$dest/TokenPilot.app"
echo "$dest/TokenPilot.app"
