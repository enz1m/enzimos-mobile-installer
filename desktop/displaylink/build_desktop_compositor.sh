#!/usr/bin/env bash
# Cross-build the enzimOS desktop compositor for the phone's Arch chroot (aarch64): the
# enzim-hyprland fork (installed as `enzimos-hyprland`, `enzimos-hyprctl`) at the revisions the desktop shell pins,
# its own aquamarine fork and Hypr libraries, and the shell's scene plugin
# (`enzui-pointer-events.so`, which also carries the material / glass renderer).
#
#   desktop/displaylink/build_desktop_compositor.sh [sysroot|libs|hyprland|plugin|stage|all]
#
# Everything installs under /opt/enzimos-hyprland (RPATH), apart from Arch's own Hyprland stack.
# The sysroot is the phone's chroot itself (Arch packages carry their headers): /usr/include,
# pkg-config / cmake files and the top-level libraries, streamed over adb (nothing is staged on
# the phone), plus the matching gcc package's libstdc++ headers and crt files.
# Install: desktop/displaylink/install_desktop_compositor.sh.
set -euo pipefail
# (the phone: ENZ_DEVICE, as the dev tools; Magisk's su by its path: not every phone has su on the PATH)
[ -n "${ENZ_DEVICE:-}" ] && export ANDROID_SERIAL=$ENZ_DEVICE
SHELL_SRC=${ENZ_SHELL_SRC:-$(cd "$(dirname "$0")/../../../.." && pwd)/os/enzimos-shell}
FORKS=${ENZ_FORKS:-$HOME/Projects/enzim_all/os}
ICED=${ENZ_ICED_SRC:-$HOME/Projects/enzim-iced}
B=${ENZ_HYPR_BUILD:-${XDG_CACHE_HOME:-$HOME/.cache}/enzui-mobile-build/hypr}
S=$B/sysroot
P=/opt/enzimos-hyprland
CHROOT=/data/local/tmp/chrootarch
JOBS=${JOBS:-$(($(nproc) - 2))}
step=${1:-all}
mkdir -p "$B/src" "$B/build" "$B/host"

pin() { git -C "$SHELL_SRC" ls-tree HEAD "vendor/$1" | awk '{print $3}'; }

sources() {
    clone() {
        local name=$1 url=$2 rev=$3
        [ -d "$B/src/$name" ] || git clone -q "$url" "$B/src/$name"
        git -C "$B/src/$name" fetch -q origin 2>/dev/null || true
        git -C "$B/src/$name" checkout -q "$rev"
    }
    clone Hyprland "$FORKS/enzim-hyprland" "$(pin Hyprland)"
    git -C "$B/src/Hyprland" submodule update -q --init --recursive
    clone aquamarine "$FORKS/enzim-aquamarine" "$(pin aquamarine)"
    # fixes on top of the pins (patches/): upstream aquamarine 7bb8bdf, a nested output's first
    # configure arriving before the compositor listens (else the monitor stays 0x0 and aborts)
    local here
    here=$(cd "$(dirname "$0")" && pwd)
    git -C "$B/src/aquamarine" am --abort 2>/dev/null || true
    for patch in "$here"/patches/aquamarine-*.patch; do
        # (skipped once the pinned revision has it: newer pins carry the upstream commit, found
        # by the patch's subject)
        subj=$(sed -n 's/^Subject: \(\[PATCH[^]]*\] \)\{0,1\}//p' "$patch" | head -1)
        if [ -n "$subj" ] && git -C "$B/src/aquamarine" log --format=%s HEAD | grep -Fx "$subj" >/dev/null; then continue; fi
        git -C "$B/src/aquamarine" -c user.name=build -c user.email=build@localhost am -q "$patch"
    done
    for lib in hyprutils hyprgraphics hyprlang hyprcursor hyprwayland-scanner hyprwire; do
        clone $lib "https://github.com/hyprwm/$lib.git" "$(pin $lib)"
    done
    clone wayland-protocols https://gitlab.freedesktop.org/wayland/wayland-protocols.git "$(pin wayland-protocols)"
}

sysroot() {
    mkdir -p "$S"
    local remote=/data/local/tmp/enz-sysroot.sh
    cat > "$B/sysroot.sh" <<EOF
cd $CHROOT
{ echo usr/include; echo usr/lib/pkgconfig; echo usr/lib/cmake; echo usr/share/pkgconfig
  echo usr/share/wayland; echo usr/share/wayland-protocols; echo usr/share/hwdata
  find usr/lib -maxdepth 1 \\( -type f -o -type l \\) \\( -name '*.so*' -o -name '*.o' \\)
  find usr/lib -mindepth 2 -maxdepth 3 -type d -name include
  chroot . /usr/bin/pacman -Qlq glibc | grep '^/usr/lib/[^/]*\\.a\$' | sed 's|^/||'
} > /data/local/tmp/enz-sysroot.list 2>/dev/null
tar -cf - -T /data/local/tmp/enz-sysroot.list 2>/dev/null
rm -f /data/local/tmp/enz-sysroot.list
EOF
    adb push "$B/sysroot.sh" $remote >/dev/null
    adb exec-out /debug_ramdisk/su -c "sh $remote" | tar -C "$S" -xf -
    adb shell /debug_ramdisk/su -c "rm -f $remote"
    ln -sfn usr/lib "$S/lib"
    # libstdc++ headers and crt files: the gcc package matching the phone's gcc-libs
    local url
    url=$(adb shell /debug_ramdisk/su -c "chroot $CHROOT /usr/bin/pacman -Sp gcc" | tr -d '\r' | grep '/gcc-[0-9]')
    mkdir -p "$B/pkgs"
    [ -f "$B/pkgs/${url##*/}" ] || curl -sSfL -o "$B/pkgs/${url##*/}" "$url"
    tar -C "$S" -xf "$B/pkgs/${url##*/}" usr/include/c++ usr/lib/gcc
    # glaze is header-only (a build dependency, not on the phone): the host's
    cp -r /usr/include/glaze "$S/usr/include/"
    # glslang's cmake config checks for its tools; only the library is linked
    mkdir -p "$S/usr/bin"
    for t in glslang glslangValidator spirv-remap; do ln -sf /usr/bin/$t "$S/usr/bin/$t"; done
}

toolchain() {
    cat > "$B/aarch64.cmake" <<EOF
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR aarch64)
set(CMAKE_SYSROOT $S)
set(CMAKE_C_COMPILER clang)
set(CMAKE_CXX_COMPILER clang++)
set(CMAKE_C_COMPILER_TARGET aarch64-unknown-linux-gnu)
set(CMAKE_CXX_COMPILER_TARGET aarch64-unknown-linux-gnu)
set(RL "-fuse-ld=lld -Wl,-rpath-link,$S$P/lib -Wl,-rpath-link,$S/usr/lib")
set(CMAKE_EXE_LINKER_FLAGS_INIT "\${RL}")
set(CMAKE_SHARED_LINKER_FLAGS_INIT "\${RL}")
set(CMAKE_MODULE_LINKER_FLAGS_INIT "\${RL}")
set(CMAKE_FIND_ROOT_PATH $S $S$P)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE BOTH)
set(CMAKE_INSTALL_RPATH $P/lib)
set(CMAKE_BUILD_WITH_INSTALL_RPATH ON)
EOF
    export PKG_CONFIG_SYSROOT_DIR=$S
    export PKG_CONFIG_LIBDIR=$S$P/lib/pkgconfig:$S$P/share/pkgconfig:$S/usr/lib/pkgconfig:$S/usr/share/pkgconfig
    export PATH=$B/host/bin:$PATH
}

cross() {
    local n=$1
    shift
    cmake -S "$B/src/$n" -B "$B/build/$n" -G Ninja --toolchain "$B/aarch64.cmake" \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_FLAGS_RELEASE='-O2 -DNDEBUG' -DCMAKE_INSTALL_PREFIX=$P \
        -DCMAKE_INSTALL_LIBDIR=lib -DBUILD_TESTING=OFF "$@" > "$B/build-$n.log" 2>&1
    cmake --build "$B/build/$n" -j "$JOBS" >> "$B/build-$n.log" 2>&1
    DESTDIR=$S cmake --install "$B/build/$n" >> "$B/build-$n.log" 2>&1
    echo "built $n"
}

libs() {
    # host tools (they run during the build)
    cmake -S "$B/src/hyprwayland-scanner" -B "$B/build-host/hws" -G Ninja -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="$B/host" >/dev/null
    cmake --build "$B/build-host/hws" >/dev/null && cmake --install "$B/build-host/hws" >/dev/null
    cmake -S "$B/src/hyprwire/scanner" -B "$B/build-host/hwscan" -G Ninja -DCMAKE_BUILD_TYPE=Release \
        -DHYPRWIRE_VERSION="$(cat "$B/src/hyprwire/VERSION")" -DCMAKE_INSTALL_PREFIX="$B/host" >/dev/null
    cmake --build "$B/build-host/hwscan" >/dev/null && cmake --install "$B/build-host/hwscan" >/dev/null
    # protocol XML only: configured with the host's pkg-config (wayland-scanner runs here)
    env -u PKG_CONFIG_SYSROOT_DIR -u PKG_CONFIG_LIBDIR meson setup --reconfigure "$B/build/wayland-protocols" \
        "$B/src/wayland-protocols" --prefix $P -Dtests=false >/dev/null 2>&1 ||
        env -u PKG_CONFIG_SYSROOT_DIR -u PKG_CONFIG_LIBDIR meson setup "$B/build/wayland-protocols" \
            "$B/src/wayland-protocols" --prefix $P -Dtests=false >/dev/null
    DESTDIR=$S meson install -C "$B/build/wayland-protocols" >/dev/null
    for n in hyprutils hyprlang hyprcursor hyprgraphics aquamarine hyprwire; do cross $n; done
}

hyprland() {
    cmake -S "$B/src/Hyprland" -B "$B/build/Hyprland" -G Ninja --toolchain "$B/aarch64.cmake" \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_FLAGS_RELEASE='-O2 -DNDEBUG' -DCMAKE_INSTALL_PREFIX=$P \
        -DCMAKE_EXPORT_COMPILE_COMMANDS=ON -DBUILD_TESTING=OFF -DNO_HYPRPM=ON -DNO_UWSM=ON -DNO_RTKIT=ON \
        > "$B/build-Hyprland.log" 2>&1
    cmake --build "$B/build/Hyprland" --target Hyprland hyprctl -j "$JOBS" >> "$B/build-Hyprland.log" 2>&1
    echo "built enz-hyprland"
}

plugin() {
    # the same steps as the shell's tools/build-sidebar-scene.py, cross-compiled
    local out=$B/plugin
    mkdir -p "$out" "$B/iced-shader"
    git -C "$ICED" archive "$(pin iced)" wgpu/src/shader | tar -C "$B/iced-shader" -xf -
    (cd "$SHELL_SRC" && CARGO_TARGET_DIR=$B/wgsl-glsl cargo build --locked --release -q --manifest-path tools/wgsl-glsl/Cargo.toml)
    "$B/wgsl-glsl/release/enzui-wgsl-glsl" "$B/iced-shader/wgpu/src/shader" "$out/material-shaders.h"
    local xml=$SHELL_SRC/protocols/enzui-material-v1.xml
    wayland-scanner server-header "$xml" "$out/enzui-material-v1-protocol.h"
    wayland-scanner private-code "$xml" "$out/enzui-material-v1-protocol.c"
    clang --target=aarch64-unknown-linux-gnu --sysroot="$S" -fPIC -c -O2 "$out/enzui-material-v1-protocol.c" -o "$out/protocol.o"
    python3 - "$B" "$SHELL_SRC" "$out" <<'PYTHON'
import json, shlex, subprocess, sys
b, shell, out = sys.argv[1:]
entry = next(e for e in json.load(open(f"{b}/build/Hyprland/compile_commands.json")) if e["file"].endswith("/LuaEventHandler.cpp"))
args = shlex.split(entry["command"]); compiler = args.pop(0); flags = []; i = 0
while i < len(args):
    a = args[i]
    if a in ("-o", "-include", "-MF", "-MT", "-MQ"): i += 2; continue
    # clang's precompiled header (-Xclang -include-pch -Xclang X, -Xclang -include -Xclang Y)
    if a == "-Xclang" and i + 1 < len(args) and args[i + 1] in ("-include-pch", "-include"): i += 4; continue
    if a in ("-c", "-MD", "-MMD", "-fmodules-ts", "-Winvalid-pch") or a.startswith(("-fmodule-mapper=", "-fdeps-format=")) or a == entry["file"]: i += 1; continue
    flags.append(a); i += 1
subprocess.run([compiler, *flags, f"-I{out}", "-fPIC", "-shared", "-fvisibility=hidden", "-O1", "-g0", "-fuse-ld=lld",
                f"{shell}/tools/enzui-sidebar-events.cpp", "-x", "none", f"{out}/protocol.o",
                "-o", f"{out}/enzui-pointer-events.so"], cwd=entry["directory"], check=True)
PYTHON
    echo "built enzui-pointer-events.so"
}

stage() {
    local st=$B/stage$P
    rm -rf "$B/stage" && mkdir -p "$st/bin" "$st/lib"
    # (the fork builds them as enz-hyprland and enz-hyprctl; installed under the desktop's names)
    cp "$B/build/Hyprland/enz-hyprland" "$st/bin/enzimos-hyprland"
    cp "$B/build/Hyprland/hyprctl/enz-hyprctl" "$st/bin/enzimos-hyprctl"
    cp -P "$S$P"/lib/*.so* "$st/lib/"
    cp "$B/plugin/enzui-pointer-events.so" "$st/lib/"
    find "$st" -type f -exec llvm-strip --strip-unneeded {} +
    du -sh "$st"
}

case $step in
sources) sources ;;
sysroot) sysroot ;;
libs) toolchain; libs ;;
hyprland) toolchain; hyprland ;;
plugin) toolchain; plugin ;;
stage) stage ;;
all) sources; [ -d "$S/usr/include/c++" ] || sysroot; toolchain; libs; hyprland; plugin; stage ;;
*) echo "usage: $0 [sources|sysroot|libs|hyprland|plugin|stage|all]"; exit 2 ;;
esac
