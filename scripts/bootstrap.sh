#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export CARGO_HOME="$PWD/.tools/cargo"
export RUSTUP_HOME="$PWD/.tools/rustup"
mkdir -p .tools
if [ ! -x "$CARGO_HOME/bin/rustup" ]; then
    curl --proto '=https' --tlsv1.2 --fail --location https://sh.rustup.rs -o .tools/rustup-init.sh
    sh .tools/rustup-init.sh -y --no-modify-path --profile minimal --default-toolchain stable
fi
export PATH="$CARGO_HOME/bin:$PATH"
rustup target add aarch64-linux-android
if [ ! -x .tools/gradle-8.11.1/bin/gradle ]; then
    gradle_zip="$PWD/.tools/gradle-8.11.1-bin.zip"
    curl --proto '=https' --tlsv1.2 --fail --location https://services.gradle.org/distributions/gradle-8.11.1-bin.zip -o "$gradle_zip"
    gradle_checksum=$(curl --proto '=https' --tlsv1.2 --fail --location https://services.gradle.org/distributions/gradle-8.11.1-bin.zip.sha256)
    printf '%s  %s\n' "$gradle_checksum" "$gradle_zip" | shasum -a 256 -c -
    unzip -q "$gradle_zip" -d .tools
fi
printf 'Local Rust and Gradle are ready. Install Xcode, Java 17 and the Android SDK prerequisites in README, then run bash scripts/build.sh.\n'
