#!/bin/bash
# Cross-compile enzimos-mobile and its file chooser (enzimos-file-chooser) for aarch64 (the workspace's
# enzimos-mobile-shell)
. "$(dirname "$0")/env.sh"
cd "$SHELL_DIR"
cp Cargo.lock "$SCRATCH/enzimos-mobile-Cargo.lock.orig"; trap 'cp "$SCRATCH/enzimos-mobile-Cargo.lock.orig" Cargo.lock' EXIT
CARGO_TARGET_DIR="${ENZ_SHELL_TARGET:-$SCRATCH/enzui-aarch64-target}" \
CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER="$SCRATCH/aarch64-cc.sh" \
CC_aarch64_unknown_linux_gnu="$SCRATCH/aarch64-cc.sh" \
AR_aarch64_unknown_linux_gnu="$SCRATCH/aarch64-ar.sh" \
PKG_CONFIG_ALLOW_CROSS=1 \
cargo build --release --target aarch64-unknown-linux-gnu -p enzimos-mobile -p enzimos-file-chooser -p enzimos-screensaver-relay "${FORK_PATCHES[@]}" 2>&1 | grep -E "^(error|warning: unused)|^\s+--> |Finished|error\[" | head -60
exit ${PIPESTATUS[0]}
