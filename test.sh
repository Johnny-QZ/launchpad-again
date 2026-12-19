#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p Build
compile() {
  swiftc -swift-version 5 -module-cache-path Build/Modules Source/[A-Z]*.swift \
    Tests/Fixtures.swift "Tests/$1.swift" -o "Build/$1"
}
compile Checks
Build/Checks "$@"
if [[ "${1:-}" == "--render" ]]; then
  compile FolderWheel
  Build/FolderWheel
fi
