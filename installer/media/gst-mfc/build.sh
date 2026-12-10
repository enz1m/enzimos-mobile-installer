#!/bin/sh
# Cross-build libgstmfc.so (Samsung MFC, Google Tensor) for the phone chroot with the workspace toolchain
# (zig cc wrapper + aarch64 sysroot from tools/dev/setup_toolchain.sh).
set -e
SCRATCH=${SCRATCH:-${XDG_CACHE_HOME:-$HOME/.cache}/enzui-mobile-build}
S=$SCRATCH/aarch64-sysroot
cd "$(dirname "$0")"
"$SCRATCH/aarch64-cc.sh" -O2 -fPIC -shared -Wall -Wno-macro-redefined -o libgstmfc.so gstmfcdec.c \
  $(PKG_CONFIG_SYSROOT_DIR=$S PKG_CONFIG_LIBDIR=$S/usr/lib/pkgconfig pkg-config --cflags --libs gstreamer-video-1.0 gstreamer-allocators-1.0)
