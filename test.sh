#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
mkdir -p build
sources=()
for file in Sources/*.swift; do
  if [[ "$file" != "Sources/main.swift" ]]; then
    sources+=("$file")
  fi
done
xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macosx26.0" -warnings-as-errors \
  "${sources[@]}" Tests/*.swift -o build/Checks
build/Checks
