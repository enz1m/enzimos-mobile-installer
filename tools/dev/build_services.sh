#!/bin/bash
# Cross-compile the phone services (enzimos-phoned, enzimos-sudo; enzimos-link, Phone Link; enzimos-quickshare,
# Quick Share: GPL-3.0, a program of its own; enzimos-dav, contacts and calendars sync) for aarch64
. "$(dirname "$0")/env.sh"
bash "$ROOT/tools/dev/build_confine.sh" || exit 1
cd "$SHELL_DIR/services/enzimos-phone"
CARGO_TARGET_DIR="$SCRATCH/enzim-services-target" \
CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER="$SCRATCH/aarch64-cc.sh" \
CC_aarch64_unknown_linux_gnu="$SCRATCH/aarch64-cc.sh" \
AR_aarch64_unknown_linux_gnu="$SCRATCH/aarch64-ar.sh" \
PKG_CONFIG_ALLOW_CROSS=1 \
cargo build --release --features service --target aarch64-unknown-linux-gnu 2>&1 | grep -E "^(error|warning)|^\s+--> |Finished|error\[" | head -60
status=${PIPESTATUS[0]}
[ "$status" = 0 ] || exit "$status"
cd "$SHELL_DIR/services/enzimos-link"
CARGO_TARGET_DIR="$SCRATCH/enzim-services-target" \
CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER="$SCRATCH/aarch64-cc.sh" \
CC_aarch64_unknown_linux_gnu="$SCRATCH/aarch64-cc.sh" \
AR_aarch64_unknown_linux_gnu="$SCRATCH/aarch64-ar.sh" \
cargo build --release --target aarch64-unknown-linux-gnu 2>&1 | grep -E "^(error|warning)|^\s+--> |Finished|error\[" | head -60
status=${PIPESTATUS[0]}
[ "$status" = 0 ] || exit "$status"
cd "$SHELL_DIR/services/enzimos-quickshare"
CARGO_TARGET_DIR="$SCRATCH/enzim-services-target" \
CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER="$SCRATCH/aarch64-cc.sh" \
CC_aarch64_unknown_linux_gnu="$SCRATCH/aarch64-cc.sh" \
AR_aarch64_unknown_linux_gnu="$SCRATCH/aarch64-ar.sh" \
PKG_CONFIG_ALLOW_CROSS=1 \
cargo build --release --target aarch64-unknown-linux-gnu 2>&1 | grep -E "^(error|warning)|^\s+--> |Finished|error\[" | head -60
status=${PIPESTATUS[0]}
[ "$status" = 0 ] || exit "$status"
cd "$SHELL_DIR/services/enzimos-dav"
CARGO_TARGET_DIR="$SCRATCH/enzim-services-target" \
CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER="$SCRATCH/aarch64-cc.sh" \
CC_aarch64_unknown_linux_gnu="$SCRATCH/aarch64-cc.sh" \
AR_aarch64_unknown_linux_gnu="$SCRATCH/aarch64-ar.sh" \
cargo build --release --target aarch64-unknown-linux-gnu 2>&1 | grep -E "^(error|warning)|^\s+--> |Finished|error\[" | head -60
exit ${PIPESTATUS[0]}
