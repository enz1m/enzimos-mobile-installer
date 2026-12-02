#!/bin/bash
# Runs INSIDE the /arch chroot: cross-build enzim-webkit for aarch64 (Arch Linux ARM sysroot /sysroot)
#   build.sh configure | build | install | package  (package: /build/wpe-aarch64.tar.zst)
set -euo pipefail
SRC=/src/webkit; B=/build/wk; SYS=/sysroot; J=${JOBS:-8}
export PKG_CONFIG_SYSROOT_DIR=$SYS
export PKG_CONFIG_LIBDIR=$SYS/usr/lib/pkgconfig:$SYS/usr/share/pkgconfig
mkdir -p /build
cat > /build/aarch64.cmake <<EOF
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR aarch64)
set(CMAKE_SYSROOT $SYS)
set(CMAKE_C_COMPILER clang)
set(CMAKE_CXX_COMPILER clang++)
set(CMAKE_C_COMPILER_TARGET aarch64-unknown-linux-gnu)
set(CMAKE_CXX_COMPILER_TARGET aarch64-unknown-linux-gnu)
set(CMAKE_ASM_COMPILER_TARGET aarch64-unknown-linux-gnu)
set(CMAKE_FIND_ROOT_PATH $SYS)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
EOF
flags="-march=armv8.2-a+crypto+dotprod -mtune=cortex-a77 -fmacro-prefix-map=$SRC=/usr/src/enzim-webkit -fmacro-prefix-map=$B=/usr/src/enzim-webkit-build"
link="-fuse-ld=lld -Wl,--thinlto-jobs=$J -Wl,--threads=$J -Wl,--thinlto-cache-dir=$B/lto-cache -Wl,--thinlto-cache-policy=cache_size_bytes=4g:cache_size=0%"
case "${1:-build}" in
configure)
  export WEBKIT_NINJA_COMPILE_MAX=$J WEBKIT_NINJA_LINK_MAX=1
  cmake -S $SRC -B $B -G Ninja -C /build/features.cmake -DCMAKE_TOOLCHAIN_FILE=/build/aarch64.cmake \
    -DPORT=WPE -DCMAKE_BUILD_TYPE=Release -DENABLE_LLVM_PROFILE_GENERATION=OFF -DUSE_PGO_PROFILE=OFF \
    -DCMAKE_LINKER_TYPE=LLD "-DCMAKE_C_FLAGS=$flags" "-DCMAKE_CXX_FLAGS=$flags" \
    -DCMAKE_INSTALL_PREFIX=/usr/local -DLIBEXEC_INSTALL_DIR=/usr/local/libexec/wpe-webkit-2.0 -DCMAKE_INSTALL_LIBDIR=lib \
    '-DCMAKE_INSTALL_RPATH=$ORIGIN' -DCMAKE_BUILD_WITH_INSTALL_RPATH=ON -DLTO_MODE=thin \
    "-DCMAKE_SHARED_LINKER_FLAGS=$link -Wl,-z,pack-relative-relocs" "-DCMAKE_EXE_LINKER_FLAGS=$link" "-DCMAKE_MODULE_LINKER_FLAGS=$link" \
    -DWPE_LOW_MEMORY_BUILD=OFF -DBWRAP_EXECUTABLE=/usr/bin/bwrap -DDBUS_PROXY_EXECUTABLE=/usr/bin/xdg-dbus-proxy -DWAYLAND_SCANNER=/usr/bin/wayland-scanner -DUNIFDEF_EXECUTABLE=/usr/bin/unifdef -DENABLE_X86_64_V3=OFF -DENABLE_MINIBROWSER=OFF -DCMAKE_EXPORT_COMPILE_COMMANDS=ON "${@:2}"
  ;;
build)
  export WEBKIT_NINJA_COMPILE_MAX=$J WEBKIT_NINJA_LINK_MAX=1
  ninja -C $B -j $J all
  ;;
install)
  rm -rf /build/stage && DESTDIR=/build/stage cmake --install $B
  ;;
package)
  # stripped engine + libwpe + flite (the voices), headers and pkg-config files for the cross sysroot
  cd /build/stage/usr/local
  find lib libexec bin -type f \( -name '*.so*' -o -path 'libexec/*' -o -path 'bin/*' \) -exec llvm-strip --strip-unneeded {} +
  cp -a /build/extra/usr/lib/. lib/ && cp -a /build/extra/usr/include/. include/
  cd /build/stage && tar -cf - usr | zstd -T0 -19 -q -f -o /build/wpe-aarch64.tar.zst
  ls -la /build/wpe-aarch64.tar.zst
  ;;
esac
