#!/usr/bin/env bash
# MaliSX2 for the Linux system: a Vulkan driver for Arm Mali GPUs on Android's own kernel driver
# (kbase, /dev/mali0; https://github.com/bmdhacks/malisx2, MIT), with Arm's vulkan-wsi-layer (MIT)
# for Wayland windows, which MaliSX2's Linux build doesn't draw to by itself. The layer is built
# here with wsi-layer-wayland.patch (our compositor has no explicit-synchronization protocol).
# The installer's `gpu` step tries it first on Mali GPUs (installer/gpu/prefer.tsv) and keeps it
# where it passes the GPU test.
#   tools/malisx2/build.sh   → build/gpu/malisx2-aarch64.tar.zst  (opt/malisx2/ in the chroot)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
SCRATCH=${SCRATCH:-${XDG_CACHE_HOME:-$HOME/.cache}/enzui-mobile-build}
SYS=$SCRATCH/aarch64-sysroot
W=${ENZ_MALISX2_WORK:-$SCRATCH/malisx2}

MALISX2_VER=0.7.0
MALISX2_COMMIT=7ff78affed53397fa66ff4599735129cad2083b7
MALISX2_URL=https://github.com/bmdhacks/malisx2/releases/download/v$MALISX2_VER/malisx2-$MALISX2_VER-aarch64.tar.gz
MALISX2_SHA256=59253324a28262a7d0653b36cbd5bc39d22d26c0491aaa52c85fc179ea3887dc
WSI_URL=https://gitlab.freedesktop.org/mesa/vulkan-wsi-layer.git
WSI_COMMIT=56e7a91f04f4e922a7869119b256770a07524518
HEADERS_URL=https://github.com/KhronosGroup/Vulkan-Headers.git
HEADERS_COMMIT=69adb3b9f65bd88e3b1794dc04dd3a9de660f13b

[ -x "$SCRATCH/aarch64-cc.sh" ] && [ -x "$SCRATCH/aarch64-cxx.sh" ] && [ -d "$SYS/usr/lib" ] \
  || { echo "no aarch64 toolchain / sysroot in $SCRATCH (tools/dev/setup_toolchain.sh)"; exit 1; }
mkdir -p "$W"

# MaliSX2's release, checked
tgz=$W/malisx2-$MALISX2_VER-aarch64.tar.gz
[ -f "$tgz" ] || curl -fsSL -o "$tgz" "$MALISX2_URL"
echo "$MALISX2_SHA256  $tgz" | sha256sum -c --quiet || { echo "the MaliSX2 release's checksum doesn't match"; exit 1; }
[ -f "$W/LICENSE.malisx2" ] || curl -fsSL -o "$W/LICENSE.malisx2" \
  "https://raw.githubusercontent.com/bmdhacks/malisx2/$MALISX2_COMMIT/LICENSE"

# a pinned checkout
fetch() {  # fetch <url> <commit> <dir>
  [ -d "$3/.git" ] || { git init -q "$3"; git -C "$3" fetch -q --depth 1 "$1" "$2"; }
  git -C "$3" checkout -q -f "$2" && git -C "$3" clean -qfdx
}
fetch "$HEADERS_URL" "$HEADERS_COMMIT" "$W/Vulkan-Headers"
fetch "$WSI_URL" "$WSI_COMMIT" "$W/vulkan-wsi-layer"
git -C "$W/vulkan-wsi-layer" apply "$HERE/wsi-layer-wayland.patch"

# the layer, cross-built (zig cc / c++ against the sysroot; Wayland's protocols and scanner from
# this computer: they're the same on every architecture)
mkdir -p "$W/pc"
cat > "$W/toolchain.cmake" <<EOF
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR aarch64)
set(CMAKE_C_COMPILER $SCRATCH/aarch64-cc.sh)
set(CMAKE_CXX_COMPILER $SCRATCH/aarch64-cxx.sh)
set(CMAKE_C_FLAGS_INIT "-isystem $W/Vulkan-Headers/include -isystem $SYS/usr/include -idirafter /usr/include")
set(CMAKE_CXX_FLAGS_INIT "-isystem $W/Vulkan-Headers/include -isystem $SYS/usr/include -idirafter /usr/include")
set(CMAKE_SHARED_LINKER_FLAGS_INIT "-L$SYS/usr/lib")
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_LINK_DEPENDS_USE_LINKER OFF)
EOF
pcver() { sed -n 's/^Version: *//p' "$SYS/usr/lib/pkgconfig/$1.pc" 2>/dev/null || echo 1.0; }
printf 'Name: wayland-client\nDescription: -\nVersion: %s\nLibs: -L%s/usr/lib -lwayland-client\nCflags: -I%s/usr/include\n' \
  "$(pcver wayland-client)" "$SYS" "$SYS" > "$W/pc/wayland-client.pc"
printf 'Name: libdrm\nDescription: -\nVersion: %s\nLibs: -L%s/usr/lib -ldrm\nCflags: -I%s/usr/include/libdrm -I%s/usr/include\n' \
  "$(pcver libdrm)" "$SYS" "$SYS" "$SYS" > "$W/pc/libdrm.pc"
cp /usr/share/pkgconfig/wayland-protocols.pc "$W/pc/"
L=$W/vulkan-wsi-layer
rm -rf "$L/build"
PKG_CONFIG_LIBDIR=$W/pc PKG_CONFIG_PATH= cmake -S "$L" -B "$L/build" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$W/toolchain.cmake" -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_WSI_WAYLAND=ON -DBUILD_WSI_HEADLESS=ON -DSELECT_EXTERNAL_ALLOCATOR=dma_buf_heaps \
  -DWSIALLOC_MEMORY_HEAP_NAME=system -DKERNEL_HEADER_DIR="$SYS/usr/include" \
  -DVULKAN_CXX_INCLUDE="$W/Vulkan-Headers/include" >/dev/null
ninja -C "$L/build" >/dev/null

# opt/malisx2: the driver, its manifest (at this path), the layer and both licenses
S=$W/stage/opt/malisx2
rm -rf "$W/stage" && mkdir -p "$S/layer"
x=$W/x && rm -rf "$x" && mkdir -p "$x" && tar -xzf "$tgz" -C "$x"
install -m755 "$x/malisx2/$MALISX2_VER/libvulkan_malisx2.so" "$S/"
python3 - "$x/malisx2/$MALISX2_VER/malisx2_icd.aarch64.json" "$S/malisx2_icd.aarch64.json" <<'EOF'
import json, sys
j = json.load(open(sys.argv[1]))
j["ICD"]["library_path"] = "/opt/malisx2/libvulkan_malisx2.so"
json.dump(j, open(sys.argv[2], "w"), indent=4)
EOF
llvm-strip -o "$S/layer/libVkLayer_window_system_integration.so" "$L/build/libVkLayer_window_system_integration.so"
install -m644 "$L/build/VkLayer_window_system_integration.json" "$S/layer/"
install -m644 "$W/LICENSE.malisx2" "$S/LICENSE.malisx2"
install -m644 "$L/LICENSE" "$S/LICENSE.vulkan-wsi-layer" 2>/dev/null || install -m644 "$L/LICENSES/MIT.txt" "$S/LICENSE.vulkan-wsi-layer"
echo "MaliSX2 $MALISX2_VER ($MALISX2_COMMIT), vulkan-wsi-layer $WSI_COMMIT + tools/malisx2/wsi-layer-wayland.patch" > "$S/VERSION"
mkdir -p "$ROOT/build/gpu"
tar --owner=0 --group=0 -C "$W/stage" -I 'zstd -19' -cf "$ROOT/build/gpu/malisx2-aarch64.tar.zst" opt
echo "built build/gpu/malisx2-aarch64.tar.zst ($(du -h "$ROOT/build/gpu/malisx2-aarch64.tar.zst" | cut -f1))"
