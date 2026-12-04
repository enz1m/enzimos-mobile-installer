#!/bin/bash
# The models enzui-mobile-ai ships, downloaded once and checked against their pinned SHA-256:
# whisper.cpp's multilingual Whisper base (q5_1: voice typing).
#   tools/ai/fetch_models.sh   → $ENZ_AI_MODELS (default /build/mobile/ai-models)
set -euo pipefail
DIR=${ENZ_AI_MODELS:-/build/mobile/ai-models}
mkdir -p "$DIR"
get() { # <file> <url> <sha256>
  if [ ! -f "$DIR/$1" ] || [ "$(sha256sum "$DIR/$1" | cut -c1-64)" != "$3" ]; then
    curl -fsSL -o "$DIR/$1.part" "$2"
    [ "$(sha256sum "$DIR/$1.part" | cut -c1-64)" = "$3" ] || { rm -f "$DIR/$1.part"; echo "$1: wrong SHA-256" >&2; exit 1; }
    mv "$DIR/$1.part" "$DIR/$1"
  fi
  echo "$DIR/$1"
}
get ggml-base-q5_1.bin https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base-q5_1.bin \
  422f1ae452ade6f30a004d7e5c6a43195e4433bc370bf23fac9cc591f01a8898
