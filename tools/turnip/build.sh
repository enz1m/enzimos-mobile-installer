#!/bin/bash
# Build Turnip (Mesa's Vulkan driver for Adreno) from Mesa main, for the phone's chroot: the
# "turnip-git" driver installer/gpu/select-driver.sh tries for chips Arch's Mesa release doesn't
# know yet (Adreno 8xx …) or fixes that haven't reached a release.
#
# Runs INSIDE an Arch Linux ARM (aarch64) system so the result matches the chroot's glibc and
# libraries: a phone's chroot (needs ~3 GB free and ~1 h), an arm64 VM or board.
#
#   tools/turnip/build.sh [mesa ref, default main]      (in the aarch64 system)
#   → turnip-git-aarch64.tar.zst  (contents: opt/turnip-git/...; tools/release/make_bundle.sh picks it
#     up from build/turnip/)
#
# KGSL backend: Android kernels have no msm DRM driver; Turnip talks to /dev/kgsl-3d0.
set -euo pipefail
REF=${1:-main}
WORK=${WORK:-/var/tmp/turnip-build}
PREFIX=/opt/turnip-git

pacman -S --needed --noconfirm git meson ninja gcc pkgconf python-mako python-packaging python-yaml \
    glslang libdrm libxshmfence wayland wayland-protocols libx11 libxrandr libxcb expat zlib zstd \
    spirv-tools spirv-llvm-translator libelf byacc flex

mkdir -p "$WORK" && cd "$WORK"
[ -d mesa ] || git clone --filter=blob:none https://gitlab.freedesktop.org/mesa/mesa.git
cd mesa && git fetch origin "$REF" && git checkout -q FETCH_HEAD
DESC=$(git describe --always --tags)

rm -rf build
meson setup build \
    --prefix=$PREFIX/usr --libdir=lib --buildtype=release -Db_ndebug=true \
    -Dvulkan-drivers=freedreno -Dfreedreno-kmds=kgsl,msm \
    -Dgallium-drivers= -Dplatforms=wayland,x11 \
    -Dglx=disabled -Degl=disabled -Dgbm=disabled -Dopengl=false -Dgles1=disabled -Dgles2=disabled \
    -Dllvm=disabled -Dshared-llvm=disabled -Dvalgrind=disabled -Dlibunwind=disabled \
    -Dbuild-tests=false -Dtools=
ninja -C build
rm -rf "$WORK/out" && DESTDIR="$WORK/out" ninja -C build install
# the ICD manifest names the library by its installed path
sed -i "s#\"library_path\": \"[^\"]*\"#\"library_path\": \"$PREFIX/usr/lib/libvulkan_freedreno.so\"#" \
    "$WORK/out$PREFIX/usr/share/vulkan/icd.d/"freedreno_icd.*.json
echo "$DESC" > "$WORK/out$PREFIX/VERSION"
tar --owner=0 --group=0 -C "$WORK/out" -I 'zstd -19' -cf "$WORK/turnip-git-aarch64.tar.zst" "${PREFIX#/}"
echo "built Turnip $DESC → $WORK/turnip-git-aarch64.tar.zst"
