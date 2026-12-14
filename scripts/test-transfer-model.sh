#!/bin/bash
set -euo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
mkdir -p macos/build
xcrun swiftc -module-cache-path "$PWD/macos/build/ModuleCache" -swift-version 5 -parse-as-library macos/Sources/NoteNaru/TransferModel.swift macos/Sources/NoteNaru/SelectedFile.swift macos/Sources/NoteNaru/ClipboardImage.swift scripts/transfer-model-test.swift -o macos/build/transfer-model-test
macos/build/transfer-model-test
