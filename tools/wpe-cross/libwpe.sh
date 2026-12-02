#!/bin/bash
# Runs INSIDE /arch: cross-build libwpe 1.16.3 for aarch64 into the sysroot (/sysroot/usr) and /build/extra
set -euxo pipefail
cd /build
cat > /build/meson-aarch64.ini <<'EOF'
[binaries]
c = ['clang', '--target=aarch64-unknown-linux-gnu', '--sysroot=/sysroot']
cpp = ['clang++', '--target=aarch64-unknown-linux-gnu', '--sysroot=/sysroot']
c_ld = 'lld'
cpp_ld = 'lld'
ar = 'llvm-ar'
strip = 'llvm-strip'
pkg-config = 'pkg-config'
[properties]
sys_root = '/sysroot'
pkg_config_libdir = '/sysroot/usr/lib/pkgconfig:/sysroot/usr/share/pkgconfig'
[host_machine]
system = 'linux'
cpu_family = 'aarch64'
cpu = 'cortex-a77'
endian = 'little'
EOF
[ -f libwpe-1.16.3.tar.xz ] || curl -fsSLO https://wpewebkit.org/releases/libwpe-1.16.3.tar.xz
rm -rf libwpe-1.16.3 && tar -xf libwpe-1.16.3.tar.xz
cd libwpe-1.16.3
PKG_CONFIG_SYSROOT_DIR=/sysroot meson setup b --cross-file /build/meson-aarch64.ini --prefix=/usr --libdir=lib --buildtype=release -Dbuild-docs=false
ninja -C b
DESTDIR=/sysroot ninja -C b install
rm -rf /build/extra && DESTDIR=/build/extra ninja -C b install
echo LIBWPE-DONE
