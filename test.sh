#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$temp/cache}"
swiftc Sources/Optimizer.swift Sources/Monitor.swift Sources/Service.swift Tests/main.swift -o "$temp/check"
"$temp/check"
