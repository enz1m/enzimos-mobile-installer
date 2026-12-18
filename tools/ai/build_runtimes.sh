#!/bin/bash
# The local AI runtimes for phones (package enzimos-mobile-ai): whisper.cpp's whisper-cli (speech to
# text) and llama.cpp's llama-server (text models), cross-built for aarch64 with the shell's
# toolchain, at the revisions enzimOS's desktop runtimes use. Laid out as the desktop's inference
# service expects them under /usr/lib/enzimos-inference:
#   speech/whisper-cli      + its libraries ($ORIGIN)
#   cpu/llama-server        CPU only
#   vulkan/llama-server     the same with ggml's Vulkan backend (Turnip on Adreno, any phone's
#                           Vulkan driver through Venus); the service uses it only where it has
#                           measured it faster
# Each program is built twice, for ARMv8.0 (every 64-bit phone) and for ARMv8.2 with dotprod and
# fp16 (most phones since 2018, several times faster), each linked with ggml in one file (a single
# C++ runtime: zig's is static); a launcher in the program's name runs the one the CPU can.
#
#   tools/ai/build_runtimes.sh            → build/ai/runtimes/ (and build/ai/runtimes.tar.zst)
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT=$PWD
SCRATCH=${ENZ_SCRATCH:-$HOME/.cache/enzui-mobile-build}
SRC=${ENZ_AI_SRC:-/build/mobile/ai-src}
OUT=$ROOT/build/ai/runtimes
WHISPER_REV=d1be6fde11ac6e0407606b4e42fe72d34add8037   # whisper.cpp 1.9.5
LLAMA_REV=08c252e221759e0f69e80f0450b295c92d2344e1
JOBS=${JOBS:-$(nproc)}
SYS=$SCRATCH/aarch64-sysroot
[ -x "$SCRATCH/aarch64-cc.sh" ] && [ -x "$SCRATCH/aarch64-cxx.sh" ] || { echo "no cross toolchain: tools/dev/setup_toolchain.sh" >&2; exit 1; }
command -v glslc >/dev/null || { echo "glslc (shaderc) is needed for the Vulkan backend" >&2; exit 1; }

fetch() { # <dir> <repo> <rev>
  if [ ! -d "$1/.git" ]; then
    git init -q "$1"
    git -C "$1" remote add origin "$2"
  fi
  if [ "$(git -C "$1" rev-parse -q --verify HEAD 2>/dev/null)" != "$3" ]; then
    git -C "$1" fetch -q --depth 1 origin "$3"
    git -C "$1" checkout -q --detach FETCH_HEAD
  fi
}
mkdir -p "$SRC"
fetch "$SRC/whisper.cpp" https://github.com/ggml-org/whisper.cpp.git $WHISPER_REV
fetch "$SRC/llama.cpp" https://github.com/ggml-org/llama.cpp.git $LLAMA_REV
# SPIRV-Headers (header-only, for ggml's Vulkan backend), with a CMake package for them
SPIRV_REV=vulkan-sdk-1.4.335.0
fetch "$SRC/SPIRV-Headers" https://github.com/KhronosGroup/SPIRV-Headers.git $SPIRV_REV
mkdir -p "$SRC/spirv-cmake"
cat > "$SRC/spirv-cmake/SPIRV-HeadersConfig.cmake" <<EOF
if(NOT TARGET SPIRV-Headers::SPIRV-Headers)
  add_library(SPIRV-Headers::SPIRV-Headers INTERFACE IMPORTED)
  set_target_properties(SPIRV-Headers::SPIRV-Headers PROPERTIES INTERFACE_INCLUDE_DIRECTORIES "$SRC/SPIRV-Headers/include")
endif()
EOF

# ggml asks for CPU levels as -march=armv8.2-a+dotprod…, which zig's compiler takes as
# -mcpu=generic+v8_2a+dotprod: a wrapper in front of the toolchain's translates
for tool in cc cxx; do
  cat > "$SRC/ai-$tool.py" <<EOF
#!/usr/bin/env python3
import os, sys
def tr(a):
    if not a.startswith("-march="):
        return a
    base, *feats = a[7:].split("+")
    if base == "armv8-a":
        cpu = "generic"
    elif base.startswith("armv8.") or base.startswith("armv9"):
        v = base[4:-2].replace(".", "_")          # armv8.2-a → 8_2, armv9-a → 9
        cpu = "generic+v" + v + "a"
    else:
        return a
    names = {"fp16": "fullfp16", "nosve": None}
    for f in feats:
        f = names.get(f, f)
        if f:
            cpu += "+" + f
    return "-mcpu=" + cpu
os.execv("$SCRATCH/aarch64-$tool.sh", ["aarch64-$tool.sh"] + [tr(a) for a in sys.argv[1:]])
EOF
  chmod +x "$SRC/ai-$tool.py"
done
# the Vulkan headers (architecture-independent: the host's), on their own include path
rm -rf "$SRC/vk-include"; mkdir -p "$SRC/vk-include"
cp -r /usr/include/vulkan /usr/include/vk_video "$SRC/vk-include/" 2>/dev/null || cp -r /usr/include/vulkan "$SRC/vk-include/"

TC=$SRC/aarch64.cmake
cat > "$TC" <<EOF
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR aarch64)
set(CMAKE_C_COMPILER $SRC/ai-cc.py)
set(CMAKE_CXX_COMPILER $SRC/ai-cxx.py)
set(CMAKE_AR $SCRATCH/aarch64-ar.sh)
set(CMAKE_RANLIB /bin/true)
set(CMAKE_FIND_ROOT_PATH $SYS)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
EOF
# (the host's glslc compiles the Vulkan shaders; the sysroot's loader is what the backend links)
COMMON=(-G Ninja -DCMAKE_TOOLCHAIN_FILE="$TC" -DCMAKE_BUILD_TYPE=Release
  -DBUILD_SHARED_LIBS=OFF -DGGML_NATIVE=OFF -DGGML_BACKEND_DL=OFF
  -DGGML_OPENMP=OFF -DCMAKE_LINK_DEPENDS_USE_LINKER=OFF)
# the CPU levels: (suffix, ggml's GGML_CPU_ARM_ARCH)
LEVELS=("armv8.0 armv8-a" "armv8.2 armv8.2-a+dotprod+fp16")

build() { # <src> <build dir> <cmake args…>
  local s=$1 b=$2; shift 2
  cmake -S "$s" -B "$b" "${COMMON[@]}" "$@" >/dev/null
  cmake --build "$b" --parallel "$JOBS" 2>&1 | grep -E "error|FAILED" | head -20 || true
}
LLAMA_OPTS=(-DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_EXAMPLES=OFF -DLLAMA_BUILD_SERVER=ON -DLLAMA_BUILD_TOOLS=ON
  -DLLAMA_BUILD_UI=OFF -DLLAMA_USE_PREBUILT_UI=OFF -DLLAMA_CURL=OFF)
VULKAN_OPTS=(-DGGML_VULKAN=ON -DVulkan_GLSLC_EXECUTABLE="$(command -v glslc)"
  -DVulkan_INCLUDE_DIR="$SRC/vk-include" -DVulkan_LIBRARY="$SYS/usr/lib/libvulkan.so"
  -DSPIRV-Headers_DIR="$SRC/spirv-cmake")
for level in "${LEVELS[@]}"; do
  read -r tag arch <<< "$level"
  build "$SRC/whisper.cpp" "$SRC/build-whisper-$tag" -DGGML_CPU_ARM_ARCH="$arch" -DGGML_VULKAN=OFF \
    -DWHISPER_BUILD_TESTS=OFF -DWHISPER_BUILD_EXAMPLES=ON -DWHISPER_BUILD_SERVER=OFF -DWHISPER_SDL2=OFF
  build "$SRC/llama.cpp" "$SRC/build-llama-cpu-$tag" -DGGML_CPU_ARM_ARCH="$arch" -DGGML_VULKAN=OFF "${LLAMA_OPTS[@]}"
done
# Vulkan: phones with a Vulkan GPU driver ggml can use have ARMv8.2 CPUs
build "$SRC/llama.cpp" "$SRC/build-llama-vulkan-armv8.2" -DGGML_CPU_ARM_ARCH=armv8.2-a+dotprod+fp16 "${LLAMA_OPTS[@]}" "${VULKAN_OPTS[@]}"

rm -rf "$OUT"
mkdir -p "$OUT/speech" "$OUT/cpu" "$OUT/vulkan"
# the launcher: the build the CPU can run (dotprod is "asimddp" in /proc/cpuinfo); the Vulkan
# build falls back to the CPU one
launcher() { # <dir> <program> <fallback for a CPU without dotprod>
  cat > "$1/$2" <<EOF
#!/bin/sh
d=\${0%/*}
grep -qw asimddp /proc/cpuinfo 2>/dev/null && exec "\$d/$2.armv8.2" "\$@"
exec "$3" "\$@"
EOF
  chmod 755 "$1/$2"
}
for tag in armv8.0 armv8.2; do
  install -m755 "$SRC/build-whisper-$tag/bin/whisper-cli" "$OUT/speech/whisper-cli.$tag"
  install -m755 "$SRC/build-llama-cpu-$tag/bin/llama-server" "$OUT/cpu/llama-server.$tag"
done
install -m755 "$SRC/build-llama-vulkan-armv8.2/bin/llama-server" "$OUT/vulkan/llama-server.armv8.2"
launcher "$OUT/speech" whisper-cli '$d/whisper-cli.armv8.0'
# (speech: greedy decoding, not five beams: on a phone's cores a short take comes back sooner, at
# almost the same accuracy)
sed -i 's|"\$@"|-bs 1 -bo 1 "\$@"|' "$OUT/speech/whisper-cli"
launcher "$OUT/cpu" llama-server '$d/llama-server.armv8.0'
launcher "$OUT/vulkan" llama-server '$d/../cpu/llama-server.armv8.0'
for f in "$OUT"/*/*; do
  [ -L "$f" ] && continue
  file -b "$f" | grep -q ELF && "$(command -v llvm-strip || echo strip)" --strip-unneeded "$f" 2>/dev/null || true
done
install -Dm644 "$SRC/whisper.cpp/LICENSE" "$OUT/licenses/whisper.cpp-LICENSE"
install -Dm644 "$SRC/llama.cpp/LICENSE" "$OUT/licenses/llama.cpp-LICENSE"
tar -C "$OUT" -c . | zstd -q -19 -T0 -f -o "$ROOT/build/ai/runtimes.tar.zst"
du -sh "$OUT"/* | sed "s|$OUT/||"
