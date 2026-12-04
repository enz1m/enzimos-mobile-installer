#!/bin/bash
# enzimOS's local inference service (enzimos-inference-service: the desktop's, unchanged) for
# phones: cross-built for aarch64 from a pinned commit, with enzimos-platform made portable to
# aarch64 (enzimos-platform-aarch64.patch: st_nlink is 32-bit there).
#
#   tools/ai/build_service.sh   → build/ai/service/{enzimos-inference,enzimos-inference-models}
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT=$PWD
SCRATCH=${ENZ_SCRATCH:-$HOME/.cache/enzui-mobile-build}
SRC=${ENZ_AI_SRC:-/build/mobile/ai-src}
SERVICE_REPO=https://github.com/enz1m/enzimos-inference-service.git
SERVICE_REV=d29f4b9d34010880aebe2786afe54a9501bb0f51
PLATFORM_REPO=https://github.com/enz1m/enzimos-packages.git
PLATFORM_REV=bfbc46409befb5bbd67e766a1175f6b0a94774d7
TOOLCHAIN=${ENZ_RUST:-1.99.1}

fetch() { # <dir> <repo> <rev>
  if [ ! -d "$1/.git" ]; then
    git init -q "$1"
    git -C "$1" remote add origin "$2"
  fi
  git -C "$1" fetch -q origin "$3" 2>/dev/null || git -C "$1" fetch -q origin
  git -C "$1" checkout -q --detach "$3"
  git -C "$1" reset -q --hard
  git -C "$1" clean -qfdx
}
mkdir -p "$SRC"
fetch "$SRC/enzimos-inference-service" "${ENZ_SERVICE_REPO:-$SERVICE_REPO}" "$SERVICE_REV"
fetch "$SRC/enzimos-packages" "$PLATFORM_REPO" "$PLATFORM_REV"
git -C "$SRC/enzimos-packages" apply "$ROOT/tools/ai/enzimos-platform-aarch64.patch"
mkdir -p "$SRC/enzimos-inference-service/.cargo"
cat > "$SRC/enzimos-inference-service/.cargo/config.toml" <<EOF
[patch."$PLATFORM_REPO"]
enzimos-platform = { path = "$SRC/enzimos-packages/crates/platform" }
EOF
cd "$SRC/enzimos-inference-service"
CARGO_TARGET_DIR=${ENZ_AI_TARGET:-/build/mobile/inference-aarch64-target} \
CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER="$SCRATCH/aarch64-cc.sh" \
CC_aarch64_unknown_linux_gnu="$SCRATCH/aarch64-cc.sh" \
  cargo "+$TOOLCHAIN" build --release --target aarch64-unknown-linux-gnu --bins 2>&1 | grep -E "^error|^warning: unused|Finished" || true
B=${ENZ_AI_TARGET:-/build/mobile/inference-aarch64-target}/aarch64-unknown-linux-gnu/release
mkdir -p "$ROOT/build/ai/service"
for b in enzimos-inference enzimos-inference-models; do
  install -m755 "$B/$b" "$ROOT/build/ai/service/$b"
  "$(command -v llvm-strip || echo strip)" "$ROOT/build/ai/service/$b"
done
install -m644 LICENSE "$ROOT/build/ai/service/LICENSE"
ls -la "$ROOT/build/ai/service"
