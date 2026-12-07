#!/bin/bash
set -euo pipefail
umask 077
source scripts/env.sh
python3 scripts/verify-release-storage.py
[[ -f .release-private/bundletool.jar ]] || { echo 'Provide official bundletool 1.18.2 at .release-private/bundletool.jar (see docs/release/README.md).'; exit 1; }
bash scripts/build-core.sh --release
.tools/gradle-8.11.1/bin/gradle -p android bundleRelease assembleRelease --console=plain
cp android/app/build/outputs/bundle/release/app-release.aab .release-private/NoteNaru-release.aab
java -jar .release-private/bundletool.jar validate --bundle=.release-private/NoteNaru-release.aab
java -jar .release-private/bundletool.jar build-apks --bundle=.release-private/NoteNaru-release.aab --output=.release-private/release.apks --overwrite --ks=.release-private/upload.p12 --ks-key-alias=upload --ks-pass=file:.release-private/password.txt --key-pass=file:.release-private/password.txt
python3 scripts/verify-release.py
