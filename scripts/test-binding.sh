#!/bin/bash
set -euo pipefail
mkdir -p macos/build
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -module-cache-path "$PWD/macos/build/ModuleCache" -parse-as-library -I macos/Generated -Xcc -fmodule-map-file=macos/Generated/notenaru_coreFFI.modulemap -L target/debug -lnotenaru_core -Xlinker -rpath -Xlinker "$PWD/target/debug" macos/Generated/notenaru_core.swift scripts/binding-smoke.swift -o macos/build/binding-smoke
scratch=$(mktemp -d "$PWD/macos/build/smoke.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
macos/build/binding-smoke "$scratch"
