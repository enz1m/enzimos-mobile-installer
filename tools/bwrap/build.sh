#!/bin/bash
# Build bubblewrap for the phone (aarch64) with enzimOS Mobile's patch for Android kernels:
#   tools/bwrap/build.sh   → build/bwrap/bwrap (packaged as bubblewrap-enzui, setuid root)
#
# Android kernels have no user, PID or IPC namespaces, which upstream bubblewrap needs for an
# ordinary user, and the Linux system is a chroot, where pivot_root fails. The patch
# (0001-android-kernels.patch): without those namespaces the sandbox shares the host's PID and IPC
# namespaces; in a chroot it is entered by chroot instead of pivot_root; installed setuid root, it
# sets the sandbox up as root while every filesystem operation runs with the caller's identity
# (setfsuid / setfsgid), and runs the program as the caller, without capabilities and with
# no_new_privs; bind sources given as /proc/self/fd/N (as flatpak passes the runtime) are resolved
# before the new mount namespace, where the descriptor's mount couldn't be bound. Flatpak apps
# need it (Store).
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT=$PWD
. tools/dev/env.sh >/dev/null 2>&1 || true
SCRATCH=${SCRATCH:-${XDG_CACHE_HOME:-$HOME/.cache}/enzui-mobile-build}
VER=0.13.1
W=$SCRATCH/bwrap-build
rm -rf "$W" && mkdir -p "$W" "$ROOT/build/bwrap"
git clone -q --branch v$VER --depth 1 https://github.com/containers/bubblewrap "$W/src"
git -C "$W/src" apply "$ROOT/tools/bwrap/0001-android-kernels.patch"
cat > "$W/cross.ini" <<EOF
[binaries]
c = '$SCRATCH/aarch64-cc.sh'
ar = '$SCRATCH/aarch64-ar.sh'
pkg-config = 'pkg-config'
[properties]
sys_root = '$SCRATCH/aarch64-sysroot'
pkg_config_libdir = '$SCRATCH/aarch64-sysroot/usr/lib/pkgconfig'
[host_machine]
system = 'linux'
cpu_family = 'aarch64'
cpu = 'aarch64'
endian = 'little'
EOF
PKG_CONFIG_SYSROOT_DIR=$SCRATCH/aarch64-sysroot PKG_CONFIG_LIBDIR=$SCRATCH/aarch64-sysroot/usr/lib/pkgconfig \
  meson setup "$W/build" "$W/src" --cross-file "$W/cross.ini" -Dselinux=disabled -Dman=disabled \
  -Dbash_completion=disabled -Dzsh_completion=disabled -Dtests=false -Dbuildtype=release >/dev/null
ninja -C "$W/build" >/dev/null
# (installed, not copied from the build tree: meson drops the build's RUNPATH, a path on this computer)
DESTDIR="$W/dest" meson install -C "$W/build" --no-rebuild >/dev/null
install -m755 "$W/dest/usr/local/bin/bwrap" "$ROOT/build/bwrap/bwrap"
# (no debug info: it names this computer's build paths)
llvm-strip --strip-all "$ROOT/build/bwrap/bwrap"
echo "$VER" > "$ROOT/build/bwrap/VERSION"
echo "build/bwrap/bwrap (bubblewrap $VER, patched)"
