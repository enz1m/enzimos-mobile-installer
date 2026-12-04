#!/bin/bash
# Voice typing's word-by-word recogniser (the desktop's enzimos-streaming-speech worker, from the
# inference service's pinned commit) for phones: sherpa-onnx's prebuilt aarch64 C API and
# onnxruntime (pinned release), and the worker cross-built against them with
# streaming-speech-mobile.patch (the microphone passed with the request: a phone's comes from its
# phone service, not PipeWire; no systemd; its threads and search from the environment).
# Run tools/ai/build_service.sh first (it checks out the service).
#
#   tools/ai/build_streaming.sh   → build/ai/streaming/{enzimos-streaming-speech,launch,*.so,LICENSE-*}
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT=$PWD
SCRATCH=${ENZ_SCRATCH:-$HOME/.cache/enzui-mobile-build}
SRC=${ENZ_AI_SRC:-/build/mobile/ai-src}
SHERPA=v2.0.3
LIB_URL=https://github.com/k2-fsa/sherpa-onnx/releases/download/$SHERPA/sherpa-onnx-$SHERPA-linux-aarch64-shared-cpu-lib.tar.bz2
LIB_SHA=e67c22b1d06a20cd5e1577d14be2d80d9be7cf555dc0732b9af3dbc37843a5dc
HEADER_URL=https://raw.githubusercontent.com/k2-fsa/sherpa-onnx/$SHERPA/sherpa-onnx/c-api/c-api.h
LICENSE_URL=https://raw.githubusercontent.com/k2-fsa/sherpa-onnx/$SHERPA/LICENSE
OUT=$ROOT/build/ai/streaming
SERVICE=$SRC/enzimos-inference-service
[ -f "$SERVICE/streaming-speech/worker.c" ] || { echo "run tools/ai/build_service.sh first" >&2; exit 1; }

mkdir -p "$SRC/sherpa" "$OUT"
cd "$SRC/sherpa"
if [ ! -f lib.tar.bz2 ] || [ "$(sha256sum lib.tar.bz2 | cut -c1-64)" != "$LIB_SHA" ]; then
  curl -fsSL -o lib.tar.bz2.part "$LIB_URL"
  [ "$(sha256sum lib.tar.bz2.part | cut -c1-64)" = "$LIB_SHA" ] || { echo "sherpa-onnx: wrong SHA-256" >&2; exit 1; }
  mv lib.tar.bz2.part lib.tar.bz2
fi
rm -rf "sherpa-onnx-$SHERPA-linux-aarch64-shared-cpu-lib"
tar xjf lib.tar.bz2
LIB=$SRC/sherpa/sherpa-onnx-$SHERPA-linux-aarch64-shared-cpu-lib/lib
[ -f c-api.h ] || curl -fsSL -o c-api.h "$HEADER_URL"
[ -f LICENSE ] || curl -fsSL -o LICENSE "$LICENSE_URL"
[ -f LICENSE-onnxruntime ] || curl -fsSL -o LICENSE-onnxruntime https://raw.githubusercontent.com/microsoft/onnxruntime/main/LICENSE

W=$SRC/streaming
rm -rf "$W"; mkdir -p "$W"
cp "$SERVICE/streaming-speech/worker.c" "$W/"
(cd "$W" && git apply -p2 "$ROOT/tools/ai/streaming-speech-mobile.patch")
"$SCRATCH/aarch64-cc.sh" -O2 -std=c11 -pthread -DENZ_NO_SYSTEMD -I "$SRC/sherpa" "$W/worker.c" \
  -L "$LIB" -Wl,-rpath,'$ORIGIN' -lsherpa-onnx-c-api -o "$OUT/enzimos-streaming-speech"
install -m755 "$SERVICE/streaming-speech/launch" "$OUT/launch"
install -m755 "$LIB/libsherpa-onnx-c-api.so" "$OUT/libsherpa-onnx-c-api.so"
install -m755 "$LIB/libonnxruntime.so" "$OUT/libonnxruntime.so"
install -m644 "$SRC/sherpa/LICENSE" "$OUT/LICENSE-sherpa-onnx"
install -m644 "$SRC/sherpa/LICENSE-onnxruntime" "$OUT/LICENSE-onnxruntime"
echo "$OUT"
