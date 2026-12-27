#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$temp/cache}"
swiftc Sources/Monitor.swift Sources/Optimizer.swift Sources/Service.swift Benchmarks/main.swift -o "$temp/benchmark"
if [[ -t 0 ]]; then
  read -rsp '16 paid DeepSeek calls. Enter API key to run, or press Ctrl-C to cancel: ' key
  echo >&2
  printf %s "$key" | "$temp/benchmark"
else
  "$temp/benchmark"
fi
