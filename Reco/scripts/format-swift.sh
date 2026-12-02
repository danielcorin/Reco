#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd -P)"
CONFIGURATION="$REPO_ROOT/.swift-format"

if ! xcrun --find swift-format >/dev/null 2>&1; then
    echo "error: swift-format was not found; install Xcode and select it with xcode-select" >&2
    exit 1
fi

# --check reports files that are not formatted and changes nothing (the gate uses it).
CHECK=0
if [[ "${1:-}" == --check ]]; then
    CHECK=1
    shift
fi

if [[ $# -gt 0 ]]; then
    FILES=("$@")
else
    FILES=()
    while IFS= read -r -d '' file; do
        FILES+=("$file")
    done < <(git -C "$REPO_ROOT" ls-files -z -- '*.swift')
fi

if [[ ${#FILES[@]} -eq 0 ]]; then
    exit 0
fi

cd "$REPO_ROOT"
if [[ "$CHECK" -eq 1 ]]; then
    STATUS=0
    for file in "${FILES[@]}"; do
        if ! xcrun swift-format format --configuration "$CONFIGURATION" "$file" | cmp -s - "$file"; then
            echo "not formatted: $file (run scripts/format-swift.sh)" >&2
            STATUS=1
        fi
    done
    exit "$STATUS"
fi
xcrun swift-format format \
    --configuration "$CONFIGURATION" \
    --in-place \
    --parallel \
    "${FILES[@]}"
