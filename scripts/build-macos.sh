#!/bin/bash
set -euo pipefail
mkdir -p macos/build/NoteNaru.app/Contents/{MacOS,Frameworks}
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
mac_sdk=$(xcrun --sdk macosx --show-sdk-path)
xcrun swiftc -module-cache-path "$PWD/macos/build/ModuleCache" -sdk "$mac_sdk" -target arm64-apple-macos14.0 -parse-as-library -swift-version 5 -I macos/Generated -Xcc -fmodule-map-file=macos/Generated/notenaru_coreFFI.modulemap -L target/debug -lnotenaru_core -Xlinker -rpath -Xlinker @executable_path/../Frameworks macos/Generated/notenaru_core.swift macos/Sources/NoteNaru/*.swift -o macos/build/NoteNaru.app/Contents/MacOS/NoteNaru
cp target/debug/libnotenaru_core.dylib macos/build/NoteNaru.app/Contents/Frameworks/
library_id=$(otool -D target/debug/libnotenaru_core.dylib | tail -1)
install_name_tool -change "$library_id" @rpath/libnotenaru_core.dylib macos/build/NoteNaru.app/Contents/MacOS/NoteNaru
cat > macos/build/NoteNaru.app/Contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleExecutable</key><string>NoteNaru</string><key>CFBundleIdentifier</key><string>personal.notenaru.mac</string><key>CFBundleName</key><string>NoteNaru</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>CFBundleShortVersionString</key><string>0.1.0</string><key>LSMinimumSystemVersion</key><string>14.0</string><key>NSLocalNetworkUsageDescription</key><string>같은 Wi-Fi의 태블릿에 사진과 PDF를 직접 전송합니다.</string></dict></plist>
PLIST
codesign --force --deep --sign - macos/build/NoteNaru.app
codesign --verify --deep --strict macos/build/NoteNaru.app
