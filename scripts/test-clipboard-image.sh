#!/bin/bash
set -euo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
mkdir -p macos/build
xcrun swiftc -module-cache-path "$PWD/macos/build/ModuleCache" -swift-version 5 -parse-as-library -I macos/Generated -Xcc -fmodule-map-file=macos/Generated/notenaru_coreFFI.modulemap -L target/debug -lnotenaru_core -Xlinker -rpath -Xlinker "$PWD/target/debug" macos/Generated/notenaru_core.swift macos/Sources/NoteNaru/SelectedFile.swift macos/Sources/NoteNaru/ClipboardImage.swift macos/Sources/NoteNaru/TransferModel.swift macos/Sources/NoteNaru/ClipboardPasteTarget.swift macos/Sources/NoteNaru/PairingCodeField.swift scripts/clipboard-image-test.swift -o macos/build/clipboard-image-test
macos/build/clipboard-image-test
