#!/bin/bash
# Cross-build enzimos-vkprobe (aarch64, against the chroot's Vulkan loader) → build/gpu/enzimos-vkprobe.
# The installer's `gpu` step pushes it and runs it once per candidate driver.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
SCRATCH=${SCRATCH:-${XDG_CACHE_HOME:-$HOME/.cache}/enzui-mobile-build}
SYS=$SCRATCH/aarch64-sysroot
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
glslangValidator -V --target-env vulkan1.1 --vn probe_spv -o "$T/probe.spv.h" "$HERE/probe.comp" >/dev/null
glslangValidator -V --target-env vulkan1.1 --vn draw_vert -o "$T/draw_vert.spv.h" "$HERE/draw.vert" >/dev/null
glslangValidator -V --target-env vulkan1.1 --vn draw_frag -o "$T/draw_frag.spv.h" "$HERE/draw.frag" >/dev/null
mkdir -p "$ROOT/build/gpu"
# Vulkan headers: the build machine's (the API is the same); the loader: the chroot's libvulkan.so.1
"$SCRATCH/aarch64-cc.sh" -O2 -std=gnu11 -Wall -I"$T" -idirafter /usr/include \
  "$HERE/enzimos-vkprobe.c" -o "$ROOT/build/gpu/enzimos-vkprobe" -L"$SYS/usr/lib" -lvulkan
echo "built build/gpu/enzimos-vkprobe"
