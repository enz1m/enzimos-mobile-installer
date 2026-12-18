#!/usr/bin/env bash
# Cross-build the enzimOS desktop shell (enzimos-shell: `enzimos-shell` and helpers) for the phone's
# Arch chroot (aarch64) at its own pinned enzUI / iced revisions: desktop mode runs it inside the
# nested Hyprland (desktop/displaylink/hyprland-nested.sh).
#   desktop/displaylink/build_desktop_shell.sh [shell checkout] [cargo args]   → prints the target dir
set -euo pipefail
. "$(dirname "$0")/../../tools/dev/env.sh"
# (the workspace's enzimos-shell, branch enzimos-mobile: the phone's desktop mode)
SRC=${1:-$DESKTOP_SHELL_DIR}; shift || true
DEVDIR=$(cd "$(dirname "$0")/../../tools/dev" && pwd)
TARGET="${ENZ_DESKTOP_TARGET:-$SCRATCH/enzimos-shell-aarch64-target}"
# libraries the linker (zig cc) doesn't carry, from the phone's chroot: libpam for the lock screen
X="$SCRATCH/aarch64-extra-libs"
if [ ! -e "$X/libpam.so" ]; then
  mkdir -p "$X" && cp "$SCRATCH/aarch64-sysroot/usr/lib/libpam.so.0.85.1" "$X/" && ln -sf libpam.so.0.85.1 "$X/libpam.so.0" && ln -sf libpam.so.0 "$X/libpam.so"
fi
# libei (input emulation, the shell since enzimos-shell main of 2026-11-29) and libxkbcommon are
# linked by name, not through pkg-config: the linker looks for them here too
for l in ei xkbcommon; do
  [ -e "$X/lib$l.so" ] || ln -sf "$SCRATCH/aarch64-sysroot/usr/lib/lib$l.so" "$X/lib$l.so"
done
cd "$SRC"
# the phone-link client (a submodule of enzimos-shell): fetched on its own, not
# with the desktop's other (several GB) submodules
[ -f vendor/phone-link/crates/host-client/Cargo.toml ] || git submodule update --init vendor/phone-link
cp Cargo.lock "$SCRATCH/enzimos-shell-Cargo.lock.orig"
trap 'cp "$SCRATCH/enzimos-shell-Cargo.lock.orig" Cargo.lock' EXIT
# cargo for the phone (aarch64, zig cc against the chroot's sysroot)
xcargo() {
  CARGO_TARGET_DIR="$TARGET" \
  CC="$DEVDIR/aarch64-cc-buildscript.sh" AR="$SCRATCH/aarch64-ar.sh" \
  CC_x86_64_unknown_linux_gnu=cc AR_x86_64_unknown_linux_gnu=ar HOST_CC=cc HOST_AR=ar \
  CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER="$SCRATCH/aarch64-cc.sh" \
  CC_aarch64_unknown_linux_gnu="$SCRATCH/aarch64-cc.sh" \
  CXX_aarch64_unknown_linux_gnu="$SCRATCH/aarch64-cxx.sh" \
  AR_aarch64_unknown_linux_gnu="$SCRATCH/aarch64-ar.sh" \
  PKG_CONFIG_ALLOW_CROSS=1 \
  CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_RUSTFLAGS="-L native=$SCRATCH/aarch64-extra-libs" \
  PKG_CONFIG_SYSROOT_DIR="$SCRATCH/aarch64-sysroot" \
  PKG_CONFIG_LIBDIR="$SCRATCH/aarch64-sysroot/usr/lib/pkgconfig:$SCRATCH/aarch64-sysroot/usr/share/pkgconfig" \
  cargo "$@"
}
xcargo build --release --locked --target aarch64-unknown-linux-gnu -p enzimos-shell -p enzimos-lock "$@"
# the live wallpaper renderer, Enzwall (its own workspace; the submodule, initialised from a local
# checkout: forks stay local)
if [ -f enzwall/Cargo.toml ]; then
  xcargo build --release --locked --target aarch64-unknown-linux-gnu --manifest-path enzwall/Cargo.toml -p enzwall
fi
echo "$TARGET/aarch64-unknown-linux-gnu/release"
