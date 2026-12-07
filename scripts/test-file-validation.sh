#!/bin/bash
set -euo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
mkdir -p macos/build/file-validation-fixtures
xcrun swiftc -module-cache-path "$PWD/macos/build/ModuleCache" -parse-as-library macos/Sources/NoteNaru/SelectedFile.swift scripts/file-validation-test.swift -o macos/build/file-validation-test
macos/build/file-validation-test "$PWD" "$PWD/macos/build/file-validation-fixtures"
