#!/bin/bash
set -euo pipefail
source scripts/env.sh
cargo build -p notenaru-core
cargo run -p notenaru-core --bin uniffi-bindgen -- generate --library target/debug/libnotenaru_core.dylib --language swift --out-dir macos/Generated
cargo run -p notenaru-core --bin uniffi-bindgen -- generate --library target/debug/libnotenaru_core.dylib --language kotlin --out-dir android/app/src/main/java --no-format
export CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER="$ANDROID_HOME/ndk/27.1.12297006/toolchains/llvm/prebuilt/darwin-x86_64/bin/aarch64-linux-android29-clang"
profile=debug
if [[ "${1:-}" == "--release" ]]; then profile=release; fi
# NDK r27 needs an explicit flexible-page-size linker option, including debug QA.
export CARGO_TARGET_AARCH64_LINUX_ANDROID_RUSTFLAGS="-C link-arg=-Wl,-z,max-page-size=16384"
if [[ "$profile" == release ]]; then
    cargo build -p notenaru-core --lib --target aarch64-linux-android --no-default-features --release
else
    cargo build -p notenaru-core --lib --target aarch64-linux-android --no-default-features
fi
mkdir -p android/app/src/main/jniLibs/arm64-v8a
cp target/aarch64-linux-android/$profile/libnotenaru_core.so android/app/src/main/jniLibs/arm64-v8a/
