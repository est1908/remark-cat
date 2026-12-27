#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source_app="$PWD/build/RemarkCat.app"
apps="$HOME/Applications"
destination="$apps/RemarkCat.app"
identifier="local.productreviewer"
legacy="$apps/Product Reviewer.app"
is_our_app() {
    [[ ! -L "$1" ]] && [[ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$1/Contents/Info.plist" 2>/dev/null || true)" == "$identifier" ]]
}

if pgrep -x ProductReviewer >/dev/null; then
    echo "Quit RemarkCat before installing this build." >&2
    exit 1
fi
codesign --verify "$source_app"
mkdir -p "$apps"
previous="$destination"
if [[ -e "$destination" || -L "$destination" ]]; then
    if ! is_our_app "$destination"; then
        echo "The destination is occupied by a different app; not replacing it." >&2
        exit 1
    fi
elif is_our_app "$legacy"; then
    previous="$legacy"
fi
stage=$(mktemp -d "$apps/.product-review-install.XXXXXX")
cleanup() {
    if [[ -e "$stage/previous.app" && ! -e "$destination" ]]; then
        mv "$stage/previous.app" "$previous" || {
            echo "Previous app remains at $stage/previous.app" >&2
            return
        }
    fi
    rm -rf -- "$stage"
}
trap cleanup EXIT
ditto "$source_app" "$stage/new.app"
codesign --verify "$stage/new.app"
if [[ -e "$previous" ]]; then mv "$previous" "$stage/previous.app"; fi
mv "$stage/new.app" "$destination"
codesign --verify "$destination"
printf '%s\n' "$destination"
