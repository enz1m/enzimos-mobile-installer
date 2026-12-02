#!/bin/bash
# Runs INSIDE /arch: cross-build flite 2.2 (all voices, unmodified) into /sysroot/usr and /build/extra
set -euxo pipefail
cd /build
[ -d flite ] || git clone -q https://github.com/festvox/flite
cd flite && git checkout -q e9e2e37c329dbe98bfeb27a1828ef9a71fa84f88 && git clean -qfdx
export CC="clang --target=aarch64-unknown-linux-gnu --sysroot=/sysroot" LDFLAGS="-fuse-ld=lld" AR=llvm-ar RANLIB=llvm-ranlib
./configure --host=aarch64-unknown-linux-gnu --build=x86_64-pc-linux-gnu --prefix=/usr --enable-shared --with-audio=none >/dev/null
make >/dev/null
make install INSTALLBINDIR=/tmp/fl-bin DESTDIR=/sysroot >/dev/null || make install prefix=/sysroot/usr INSTALLBINDIR=/tmp/fl-bin >/dev/null
mkdir -p /build/extra/usr/lib && cp -a /sysroot/usr/lib/libflite*.so* /build/extra/usr/lib/
ls /sysroot/usr/lib/ | grep -c libflite_cmu_us_rms
echo FLITE-DONE
