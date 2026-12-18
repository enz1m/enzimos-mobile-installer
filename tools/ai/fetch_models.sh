#!/bin/bash
# The models enzimos-mobile-ai ships, downloaded once and checked against their pinned SHA-256:
# whisper.cpp's multilingual Whisper base (q5_1: voice typing in any language), and for word-by-word
# voice typing in English the desktop's streaming pair: Banafo's Kroko Community 64-L English
# streaming Zipformer (CC BY-SA; its container unpacked into the four files sherpa-onnx reads, each
# unchanged) and Silero VAD (MIT), from the enzimOS model catalog.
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
get kroko-en-streaming.data https://ai.enzim.dev/v1/models/kroko-en-streaming/Kroko-EN-Community-64-L-Streaming-001.data \
  59a1e64cfbe33d35096f69056c484f02778a5d2c0c95016d3e2948588fc72e9c
get silero_vad.onnx https://ai.enzim.dev/v1/models/silero-vad/silero_vad.onnx \
  9e2449e1087496d8d4caba907f23e0bd3f78d91fa552479bb9c23ac09cbb1fd6
# the container: four (little-endian u32 size, bytes) entries after a JSON header
python3 -I - "$DIR/kroko-en-streaming.data" "$DIR/kroko-en-streaming" <<'PY'
import json, os, struct, sys
src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
with open(src, "rb") as f:
    def size(limit):
        n = struct.unpack("<I", f.read(4))[0]
        assert 0 < n <= limit, "bad container"
        return n
    h = json.loads(f.read(size(4096)))
    assert h["type"] == "zipformer2" and h["language"]["iso"] == "EN", "not Kroko English"
    for name, limit in (("encoder.onnx", 160_000_000), ("decoder.onnx", 1_000_000), ("joiner.onnx", 1_000_000), ("tokens.txt", 100_000)):
        with open(os.path.join(out, name), "wb") as o:
            o.write(f.read(size(limit)))
    assert f.read(1) == b"", "trailing data"
PY
echo "$DIR/kroko-en-streaming"
