#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if ! xcrun --find swiftc >/dev/null 2>&1; then
    echo "Run xcode-select --install, then try again." >&2
    exit 1
fi
if [[ ${1:-} != --without-transcription ]]; then
    bash setup-transcription.sh
fi
bash build.sh
bash install.sh
