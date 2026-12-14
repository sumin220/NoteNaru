#!/bin/bash
set -euo pipefail
source scripts/env.sh
cargo test --workspace
.tools/gradle-8.11.1/bin/gradle -p android testDebugUnitTest --console=plain
bash scripts/test-binding.sh
bash scripts/test-file-validation.sh
bash scripts/test-transfer-model.sh
bash scripts/test-clipboard-image.sh
python3 scripts/verify-runtime-files.py
python3 scripts/verify-docs.py
python3 scripts/test-release-checks.py
python3 scripts/verify-release-docs.py
