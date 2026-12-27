#!/bin/bash
set -euo pipefail

brew_bin=$(command -v brew || true)
if [[ -z "$brew_bin" ]]; then
    for candidate in /opt/homebrew/bin/brew /usr/local/bin/brew; do
        if [[ -x "$candidate" ]]; then brew_bin="$candidate"; break; fi
    done
fi
if [[ -z "$brew_bin" ]]; then
    echo "Install Homebrew from https://brew.sh/, then run this script again." >&2
    exit 1
fi

model_dir="$HOME/Library/Application Support/Product Reviewer/Models"
model="$model_dir/ggml-large-v3-turbo-q5_0.bin"
sha256=394221709cd5ad1f40c46e6031ca61bce88931e6e088c188294c6d5a55ffa7e2
mkdir -p "$model_dir"
if [[ ! -x "$("$brew_bin" --prefix)/bin/whisper-cli" ]]; then
    HOMEBREW_NO_INSTALL_UPGRADE=1 "$brew_bin" install whisper.cpp
fi
check_model() {
    printf '%s  %s\n' "$sha256" "$1" | /usr/bin/shasum -a 256 -c -s
}
if [[ ! -f "$model" ]] || ! check_model "$model"; then
    echo "Downloading multilingual Whisper Large v3 Turbo (about 550 MiB)…"
    partial=$(mktemp "$model_dir/.whisper.XXXXXX")
    trap 'rm -f -- "$partial"' EXIT
    /usr/bin/curl --fail --location --retry 3 --proto '=https' \
        --output "$partial" \
        'https://huggingface.co/ggerganov/whisper.cpp/resolve/fb5ed9369c26eaf08392504d8446da431e0fffb9/ggml-large-v3-turbo-q5_0.bin'
    check_model "$partial" || { echo "Model checksum mismatch." >&2; exit 1; }
    mv -f -- "$partial" "$model"
fi
printf "%s\n" "$("$brew_bin" --prefix)/bin/whisper-cli" > "$model_dir/../whisper-cli.path"
echo "Local transcription is ready."
