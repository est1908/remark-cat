#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
say -o "$d/inside-one.aiff" "The blue train is late."
say -o "$d/outside.aiff" "Banana banana banana."
say -o "$d/inside-two.aiff" "The green frog is in the garden."
xcrun swiftc -target "$(uname -m)-apple-macosx15.0" -parse-as-library \
    src/ReviewEditor.swift src/ReviewExport.swift src/ReviewSegments.swift src/ScreenshotAnnotation.swift src/ReviewNaming.swift tests/ReviewSmoke.swift -o "$d/tests"
"$d/tests" "$d"
unzip -Z1 "$d/test.zip" | grep -Fx "Product Review/action-1-2.png"
unzip -p "$d/test.zip" '*/PROMPT.md' | grep -q 'Исправить меню.'
! unzip -p "$d/test.zip" '*/PROMPT.md' | grep -Ei 'green frog|banana'

unzip -p "$d/text-only.zip" '*/PROMPT.md' | grep -q 'Исправить меню.'
! unzip -Z1 "$d/text-only.zip" | grep -E '\.png$'
