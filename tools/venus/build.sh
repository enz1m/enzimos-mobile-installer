#!/usr/bin/env bash
# Build the Venus server for Android: virglrenderer's vtest server and render server (our fork,
# branch enzimos-mobile: mappable memory through AHardwareBuffers), cross-built with the host repo's
# Android NDK. Linux apps in the chroot then reach the phone's own Vulkan driver through Mesa's
# Venus driver (the chroot's vulkan-virtio); the installer's `gpu` step tries it after the Mesa
# hardware drivers and before software rendering.
# Also builds the client, Mesa's Venus driver with tools/venus/mesa-patches (cached non-coherent memory
# for fast GPU readback), through tools/turnip/cross-build.sh (needs tools/dev/setup_toolchain.sh).
#   tools/venus/build.sh      → build/gpu/venus-server.tar.zst  (opt/venus-server/ in the chroot)
#                               build/gpu/venus-client.tar.zst  (opt/venus/)
set -euo pipefail
. "$(dirname "$0")/../dev/env.sh"
SRC=${ENZ_VIRGL_SRC:-$WS/os/enzim-virglrenderer}
[ -f "$SRC/meson.build" ] || { echo "no virglrenderer checkout at $SRC (tools/workspace.sh)"; exit 1; }
NDK=$(sed -n 's/^ndk.dir=//p' "$HOST_DIR/local.properties" 2>/dev/null || true)
NDK=${NDK:-${ANDROID_NDK_HOME:-}}
[ -d "$NDK" ] || { echo "no Android NDK (the host repo's local.properties: ndk.dir=, or ANDROID_NDK_HOME)"; exit 1; }
BIN=$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin
OUT=$SCRATCH/venus-android
mkdir -p "$OUT"
cat > "$OUT/cross.ini" <<INI
[binaries]
c = '$BIN/aarch64-linux-android30-clang'
cpp = '$BIN/aarch64-linux-android30-clang++'
ar = '$BIN/llvm-ar'
strip = '$BIN/llvm-strip'
pkg-config = '/bin/false'
[built-in options]
c_args = ['-DVK_USE_PLATFORM_ANDROID_KHR']
[host_machine]
system = 'android'
cpu_family = 'aarch64'
cpu = 'armv8'
endian = 'little'
INI
B=$OUT/build
if [ ! -f "$B/build.ninja" ]; then
  meson setup "$B" "$SRC" --cross-file "$OUT/cross.ini" -Dvrend=false -Dvenus=true -Dplatforms= \
    -Ddrm-renderers= -Dvideo=false -Dtests=false -Dbuildtype=release >/dev/null
fi
ninja -C "$B" >/dev/null
S=$OUT/stage/opt/venus-server
rm -rf "$OUT/stage" && mkdir -p "$S"
install -m755 "$B/vtest/virgl_test_server" "$B/server/virgl_render_server" "$B/src/libvirglrenderer.so" "$S/"
"$BIN/llvm-strip" "$S/virgl_test_server" "$S/virgl_render_server" "$S/libvirglrenderer.so"
install -m755 "$ROOT/installer/gpu/venus-server.sh" "$S/"
echo "virglrenderer $(git -C "$SRC" rev-parse --short HEAD) (enzim-virglrenderer)" > "$S/VERSION"
mkdir -p "$ROOT/build/gpu"
tar --owner=0 --group=0 -C "$OUT/stage" -I 'zstd -19' -cf "$ROOT/build/gpu/venus-server.tar.zst" opt
echo "built build/gpu/venus-server.tar.zst ($(du -h "$ROOT/build/gpu/venus-server.tar.zst" | cut -f1); $(cat "$S/VERSION"))"

# the client: the Mesa release the patches are made against
bash "$ROOT/tools/turnip/cross-build.sh" venus "${ENZ_VENUS_MESA_REF:-mesa-26.3.1}" virtio
# (named apart from the Turnip builds, which the installer unpacks on Adrenos only)
mv -f "$ROOT/build/gpu/venus-aarch64.tar.zst" "$ROOT/build/gpu/venus-client.tar.zst"
echo "built build/gpu/venus-client.tar.zst"
