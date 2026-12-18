#!/usr/bin/env bash
# Cross-build an enzUI app (aarch64, for the phone's Arch chroot). With ENZ_LOCAL_FORKS=1 (default) it
# builds against the workspace's enzUI / iced / WebKit adapter checkouts instead of the revisions the
# app pins (its git dependencies are overridden with `--config patch...`; its Cargo.lock is restored).
#   tools/dev/build_enzui_app.sh <app name (<workspace>/apps/<name>) or dir> [extra cargo args]   → prints the target dir
set -euo pipefail
. "$(dirname "$0")/env.sh"
APP=${1:?app name or dir}; shift
[ -d "$APP" ] || APP=$(app_dir "$APP")
APP=$(cd "$APP" && pwd)
DEVDIR=$(cd "$(dirname "$0")" && pwd)
CFG=("${FORK_PATCHES[@]}")
NAME=$(basename "$APP")
# apps share one target dir (enzUI / iced compile once); ENZ_APP_TARGET overrides
TARGET="${ENZ_APP_TARGET:-$SCRATCH/enzim-apps-aarch64-target}"
cd "$APP"
# an app without its own toolchain pin builds with the shell's (the one with the aarch64 target)
if [ -z "${RUSTUP_TOOLCHAIN:-}" ] && [ ! -f rust-toolchain.toml ] && [ ! -f rust-toolchain ]; then
  export RUSTUP_TOOLCHAIN=$(sed -n 's/^channel *= *"\(.*\)"/\1/p' "$SHELL_DIR/rust-toolchain.toml")
fi
cp Cargo.lock "$SCRATCH/$NAME-Cargo.lock.orig"
trap 'cp "$SCRATCH/$NAME-Cargo.lock.orig" Cargo.lock' EXIT
CARGO_TARGET_DIR="$TARGET" \
CC="$DEVDIR/aarch64-cc-buildscript.sh" AR="$SCRATCH/aarch64-ar.sh" \
CC_x86_64_unknown_linux_gnu=cc AR_x86_64_unknown_linux_gnu=ar HOST_CC=cc HOST_AR=ar \
CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER="$SCRATCH/aarch64-cc.sh" \
CC_aarch64_unknown_linux_gnu="$SCRATCH/aarch64-cc.sh" \
CXX_aarch64_unknown_linux_gnu="$SCRATCH/aarch64-cxx.sh" \
AR_aarch64_unknown_linux_gnu="$SCRATCH/aarch64-ar.sh" \
PKG_CONFIG_ALLOW_CROSS=1 \
PKG_CONFIG_SYSROOT_DIR="$SCRATCH/aarch64-sysroot" \
PKG_CONFIG_LIBDIR="$SCRATCH/aarch64-sysroot/usr/lib/pkgconfig:$SCRATCH/aarch64-sysroot/usr/share/pkgconfig" \
AARCH64_UNKNOWN_LINUX_GNU_OPENSSL_LIB_DIR="$SCRATCH/aarch64-sysroot/usr/lib" \
AARCH64_UNKNOWN_LINUX_GNU_OPENSSL_INCLUDE_DIR="$SCRATCH/aarch64-sysroot/usr/include" \
ENZ_MOBILE_BUILD=1 \
cargo build --release --target aarch64-unknown-linux-gnu "${CFG[@]}" "$@"
echo "$TARGET/aarch64-unknown-linux-gnu/release"
