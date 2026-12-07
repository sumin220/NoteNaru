#!/bin/bash
set -euo pipefail
bash scripts/build-core.sh
bash scripts/build-macos.sh
source scripts/env.sh
.tools/gradle-8.11.1/bin/gradle -p android assembleDebug --console=plain
