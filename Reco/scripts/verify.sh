#!/bin/bash
# Reco's gate: every tracked Swift file is formatted, then an unsigned build and the unit tests.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
scripts/format-swift.sh --check
xcodebuild -quiet -project Reco.xcodeproj -scheme Reco -destination 'platform=macOS' \
    -derivedDataPath build CODE_SIGNING_ALLOWED=NO ENABLE_CODE_COVERAGE=NO build test
