#!/bin/bash
# Cross-build a Mesa Vulkan driver on an x86_64 PC for the phone's chroot, with the same zig
# toolchain and aarch64 sysroot the shell builds with (tools/dev/setup_toolchain.sh): Turnip (Mesa's
# driver for Adreno, KGSL backend) or the Venus client. Faster than tools/turnip/build.sh (inside an
# aarch64 Arch) and needs no space on the phone.
#
#   tools/turnip/cross-build.sh <name> <mesa ref> [freedreno | virtio]
#     turnip-git     main         newest chips (Adreno 8xx: 8 Elite, 8 Elite Gen 5) and fixes not in
#                                 a release yet
#     turnip-legacy  mesa-25.0.7  an older release for phones whose kernel the newest Turnip trips on
#     venus          <release> virtio   the Venus client, with tools/venus/mesa-patches applied
#   (every build gets tools/mesa-wsi-patches where they apply: window buffers the compositor lends)
#                                       (tools/venus/build.sh builds it)
#   → build/gpu/<name>-aarch64.tar.zst (opt/<name>/…; installed and tried by the installer's `gpu` step)
set -euo pipefail
NAME=${1:?name, e.g. turnip-git}
REF=${2:?mesa ref, e.g. main}
DRIVER=${3:-freedreno}
case $DRIVER in
  freedreno) KMDS=(-Dfreedreno-kmds=kgsl,msm); PATCHES="";;
  virtio) KMDS=(); PATCHES=$(cd "$(dirname "$0")/../venus/mesa-patches" && pwd);;
  *) echo "driver: freedreno or virtio"; exit 1;;
esac
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
SCRATCH=${SCRATCH:-${XDG_CACHE_HOME:-$HOME/.cache}/enzui-mobile-build}
SYS=$SCRATCH/aarch64-sysroot
WORK=${TURNIP_WORK:-$SCRATCH/turnip}
PREFIX=/opt/$NAME
[ -d "$SYS/usr/lib" ] || { echo "no sysroot: tools/dev/setup_toolchain.sh"; exit 1; }

mkdir -p "$WORK"
[ -d "$WORK/mesa" ] || git clone --filter=blob:none https://gitlab.freedesktop.org/mesa/mesa.git "$WORK/mesa"
SRC=$WORK/src-$NAME
if [ ! -d "$SRC" ]; then git -C "$WORK/mesa" worktree add -f --detach "$SRC" "$REF"; fi
git -C "$SRC" fetch -q origin "$REF" 2>/dev/null || true
git -C "$SRC" checkout -q -f --detach "$(git -C "$WORK/mesa" rev-parse "$REF^{commit}" 2>/dev/null || echo FETCH_HEAD)"
DESC=$(git -C "$SRC" describe --always --tags)
if [ -n "$PATCHES" ]; then
  for p in "$PATCHES"/*.patch; do git -C "$SRC" apply "$p" || { echo "$(basename "$p") doesn't apply to $REF"; exit 1; }; done
  DESC="$DESC+$(ls "$PATCHES"/*.patch | wc -l) patches"
fi
# every build: the WSI's lent window buffers (tools/mesa-wsi-patches; a release they don't apply to
# presents as before, through the software path)
for p in "$HERE"/../mesa-wsi-patches/*.patch; do
  if git -C "$SRC" apply --check "$p" 2>/dev/null; then
    git -C "$SRC" apply "$p" && DESC="$DESC+$(basename "$p" .patch | cut -d- -f2-3)"
  else
    echo "note: $(basename "$p") doesn't apply to $REF: built without it"
  fi
done

# the protocol XML files (the sysroot has only the chroot's .pc for them): the same release, fetched
WPV=$(sed -n 's/^Version: *//p' "$SYS/usr/share/pkgconfig/wayland-protocols.pc")
WPD=$WORK/wayland-protocols-$WPV
[ -d "$WPD" ] || git clone -q --depth 1 --branch "$WPV" https://gitlab.freedesktop.org/wayland/wayland-protocols.git "$WPD"
mkdir -p "$WORK/wlp-pc"
printf 'pkgdatadir=%s\nName: Wayland Protocols\nDescription: Wayland protocol files\nVersion: %s\n' "$WPD" "$WPV" \
  > "$WORK/wlp-pc/wayland-protocols.pc"
# pkg-config looks only in the sysroot
cat > "$WORK/pkg-config-aarch64" <<EOF
#!/bin/sh
case "\$*" in *wayland-protocols*) PKG_CONFIG_LIBDIR=$WORK/wlp-pc exec pkg-config "\$@";; esac
# (SPIRV-Tools is never found: see EXTRA below; older Mesa has no option to turn it off)
case "\$*" in *SPIRV-Tools*) exit 1;; esac
export PKG_CONFIG_SYSROOT_DIR=$SYS
export PKG_CONFIG_LIBDIR=$SYS/usr/lib/pkgconfig:$SYS/usr/share/pkgconfig
# (the sysroot's /usr/include goes last, after the toolchain's C++ headers: see c_args)
export PKG_CONFIG_SYSTEM_INCLUDE_PATH=$SYS/usr/include
unset PKG_CONFIG_PATH
exec pkg-config "\$@"
EOF
chmod +x "$WORK/pkg-config-aarch64"
# the shell's zig wrappers, plus: meson passes "-Wl,--version-script <file>" as two arguments (zig
# takes the file for an input) and an rpath into the sysroot (meaningless on the phone)
for t in cc cxx; do
  cat > "$WORK/aarch64-$t.py" <<EOF
#!/usr/bin/env python3
import os, sys
a, out = sys.argv[1:], []
while a:
    x = a.pop(0)
    if x == "-Wl,--version-script" and a:
        out.append("-Wl,--version-script=" + a.pop(0)); continue
    if x.startswith("-Wl,-rpath,$SYS"):
        continue
    out.append(x)
os.execv("$SCRATCH/aarch64-$t.sh", ["$SCRATCH/aarch64-$t.sh"] + out)
EOF
  chmod +x "$WORK/aarch64-$t.py"
done
cat > "$WORK/cross-aarch64.ini" <<EOF
[binaries]
c = '$WORK/aarch64-cc.py'
cpp = '$WORK/aarch64-cxx.py'
ar = '$SCRATCH/aarch64-ar.sh'
strip = 'llvm-strip'
pkg-config = '$WORK/pkg-config-aarch64'
[built-in options]
c_args = ['-idirafter', '$SYS/usr/include']
cpp_args = ['-idirafter', '$SYS/usr/include']
c_link_args = ['-L$SYS/usr/lib', '-Wl,-z,nodelete', '-Wl,--build-id=sha1']
cpp_link_args = ['-L$SYS/usr/lib', '-Wl,-z,nodelete', '-Wl,--build-id=sha1']
[host_machine]
system = 'linux'
cpu_family = 'aarch64'
cpu = 'armv8-a'
endian = 'little'
EOF

# wayland-scanner must match the sysroot's libwayland version: a host build of the same release
WLV=$(sed -n 's/^Version: *//p' "$SYS/usr/lib/pkgconfig/wayland-client.pc")
HOST=$WORK/host-wayland-$WLV
if [ ! -x "$HOST/bin/wayland-scanner" ]; then
  rm -rf "$WORK/wayland-$WLV" "$WORK/wl-build-$WLV"
  git clone -q --depth 1 --branch "$WLV" https://gitlab.freedesktop.org/wayland/wayland.git "$WORK/wayland-$WLV"
  meson setup "$WORK/wl-build-$WLV" "$WORK/wayland-$WLV" --prefix="$HOST" -Dlibraries=false \
      -Ddocumentation=false -Dtests=false -Ddtd_validation=false >/dev/null
  ninja -C "$WORK/wl-build-$WLV" install >/dev/null
fi
cat > "$WORK/native.ini" <<EOF
[binaries]
wayland-scanner = '$HOST/bin/wayland-scanner'
[built-in options]
pkg_config_path = ['$HOST/lib/pkgconfig']
EOF

# (-z nodelete above: the driver's static libc++ registers exit handlers inside it; the Vulkan loader
# unloads the driver at vkDestroyInstance, and the process would then crash in exit() calling into it)
# zig links its own C++ runtime (libc++) into the driver; SPIRV-Tools (optional for Turnip) is a
# libstdc++ library, and two C++ runtimes in one process crash (SIGSEGV at the first device use)
EXTRA=()
grep -q "'spirv-tools'" "$SRC"/meson.options "$SRC"/meson_options.txt 2>/dev/null && EXTRA+=(-Dspirv-tools=disabled)
# (libdisplay-info reads monitors' EDIDs, for direct display output only; Arch changes its soname, and
# the driver then doesn't load)
grep -q "'display-info'" "$SRC"/meson.options "$SRC"/meson_options.txt 2>/dev/null && EXTRA+=(-Ddisplay-info=disabled)

B=$WORK/build-$NAME
rm -rf "$B"
meson setup "$B" "$SRC" --cross-file "$WORK/cross-aarch64.ini" --native-file "$WORK/native.ini" \
    --prefix=$PREFIX/usr --libdir=lib --buildtype=release -Db_ndebug=true \
    -Dvulkan-drivers=$DRIVER "${KMDS[@]}" \
    -Dgallium-drivers= -Dplatforms=wayland \
    -Dglx=disabled -Degl=disabled -Dgbm=disabled -Dopengl=false -Dgles1=disabled -Dgles2=disabled \
    -Dllvm=disabled -Dshared-llvm=disabled -Dvalgrind=disabled -Dlibunwind=disabled \
    -Dzstd=enabled -Dexpat=disabled -Dbuild-tests=false -Dtools= -Dvulkan-layers= "${EXTRA[@]}" >"$WORK/$NAME-setup.log" 2>&1 \
  || { tail -30 "$WORK/$NAME-setup.log"; exit 1; }
ninja -C "$B" >"$WORK/$NAME-build.log" 2>&1 || { grep -E "error|FAILED" "$WORK/$NAME-build.log" | head -30; exit 1; }
OUT=$WORK/out-$NAME
rm -rf "$OUT" && DESTDIR="$OUT" ninja -C "$B" install >/dev/null
# only the driver and its manifest (named by its installed path)
find "$OUT$PREFIX/usr" -mindepth 1 -maxdepth 1 ! -name lib ! -name share -exec rm -rf {} +
LIB=$OUT$PREFIX/usr/lib/libvulkan_$DRIVER.so
llvm-strip --strip-unneeded "$LIB"
if readelf -d "$LIB" | grep -E "NEEDED.*(stdc\+\+|SPIRV)"; then
  echo "the driver links a libstdc++ library: it would crash beside zig's libc++"; exit 1
fi
if readelf -d "$LIB" | grep "NEEDED.*display-info"; then
  echo "the driver links libdisplay-info: it would stop loading when Arch updates it"; exit 1
fi
# (one manifest name, as installer/gpu/drivers.tsv lists it; a cross build calls it by the CPU)
J=$OUT$PREFIX/usr/share/vulkan/icd.d
for j in "$J"/${DRIVER}_icd*.json; do [ "$j" = "$J/${DRIVER}_icd.aarch64.json" ] || mv -f "$j" "$J/${DRIVER}_icd.aarch64.json"; done
sed -i "s#\"library_path\": \"[^\"]*\"#\"library_path\": \"$PREFIX/usr/lib/libvulkan_$DRIVER.so\"#" \
    "$J/${DRIVER}_icd.aarch64.json"
echo "$DESC" > "$OUT$PREFIX/VERSION"
mkdir -p "$ROOT/build/gpu"
tar --owner=0 --group=0 -C "$OUT" -I 'zstd -19' -cf "$ROOT/build/gpu/$NAME-aarch64.tar.zst" "${PREFIX#/}"
echo "built $NAME (Mesa $DESC) → build/gpu/$NAME-aarch64.tar.zst ($(du -h "$ROOT/build/gpu/$NAME-aarch64.tar.zst" | cut -f1))"
