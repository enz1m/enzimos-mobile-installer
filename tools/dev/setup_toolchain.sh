#!/bin/bash
# setup_toolchain.sh [check] — the cross toolchain for enzimos-mobile, enzimos-phoned and the enzim apps
# (aarch64 glibc binaries for the phone's Arch Linux ARM chroot), in $SCRATCH (see env.sh).
#
#   zig 0.14.0 as the C compiler / linker (`zig cc -target aarch64-linux-gnu.2.38`), wrapped by
#   aarch64-cc.sh / aarch64-ar.sh; an aarch64 sysroot (the chroot's /usr/lib + /usr/include) that
#   pkg-config and the linker resolve against. Rust: the toolchain in shell/rust-toolchain.toml with
#   the aarch64-unknown-linux-gnu target. The APK additionally needs the Android SDK + NDK 27
#   (local.properties) and `cargo install cargo-ndk`.
#
# The sysroot is pulled from a phone whose chroot is already installed (installer/install.sh), so
# the libraries match what the binaries run against. Re-run the sysroot step after a `pacman -Syu`
# in the chroot that moved library versions.
#
#   check  only report what is missing (changes nothing)
set -euo pipefail
. "$(dirname "$0")/env.sh"
ZIG_VER=0.14.0
CHECK=${1:-}
ok() { echo "  ok  $*"; }
miss() { echo "  --  $*"; MISSING=1; }
MISSING=0

echo "toolchain folder: $SCRATCH"
mkdir -p "$SCRATCH"

# 1. zig
if [ -x "$SCRATCH/zig/zig" ] && [ "$("$SCRATCH/zig/zig" version)" = "$ZIG_VER" ]; then
  ok "zig $ZIG_VER"
elif [ "$CHECK" = check ]; then
  miss "zig $ZIG_VER"
else
  echo "  downloading zig $ZIG_VER"
  tmp=$(mktemp -d)
  curl -fL "https://ziglang.org/download/$ZIG_VER/zig-linux-x86_64-$ZIG_VER.tar.xz" -o "$tmp/zig.tar.xz"
  tar -C "$tmp" -xf "$tmp/zig.tar.xz"
  rm -rf "$SCRATCH/zig"
  mv "$tmp/zig-linux-x86_64-$ZIG_VER" "$SCRATCH/zig"
  rm -rf "$tmp"
  ok "zig $ZIG_VER"
fi

# 2. compiler / archiver wrappers
if [ -x "$SCRATCH/aarch64-cc.sh" ] && [ -x "$SCRATCH/aarch64-cxx.sh" ] && [ -x "$SCRATCH/aarch64-ar.sh" ]; then
  ok "aarch64-cc.sh / aarch64-cxx.sh / aarch64-ar.sh"
elif [ "$CHECK" = check ]; then
  miss "aarch64-cc.sh / aarch64-ar.sh"
else
  cat > "$SCRATCH/aarch64-cc.sh" <<'EOF'
#!/usr/bin/env python3
# zig cc as an aarch64-linux-gnu (glibc 2.38) C compiler/linker; drops flags zig rejects and any
# target the caller passes (cc-rs adds --target=aarch64-unknown-linux-gnu, which zig misreads)
import os, sys
src, args, skip = sys.argv[1:], [], False
for a in src:
    if skip:
        skip = False
        continue
    if a in ("-target", "--target"):
        skip = True
        continue
    if "--fix-cortex-a53-843419" in a or a == "-fuse-ld=lld" or a.startswith("-B") or a.startswith("--target="):
        continue
    args.append(a)
zig = os.path.join(os.path.dirname(os.path.realpath(__file__)), "zig", "zig")  # beside this wrapper
os.execv(zig, ["zig", "cc", "-target", "aarch64-linux-gnu.2.38"] + args)
EOF
  sed 's/"zig", "cc", /"zig", "c++", /' "$SCRATCH/aarch64-cc.sh" > "$SCRATCH/aarch64-cxx.sh"
  chmod 755 "$SCRATCH/aarch64-cxx.sh"
  printf '#!/bin/sh\n# zig ar (zig beside this wrapper)\nexec "$(dirname "$(readlink -f "$0")")/zig/zig" ar "$@"\n' > "$SCRATCH/aarch64-ar.sh"
  chmod 755 "$SCRATCH/aarch64-cc.sh" "$SCRATCH/aarch64-ar.sh"
  ok "aarch64-cc.sh / aarch64-ar.sh"
fi

# 3. sysroot from the phone's chroot
SYS=$SCRATCH/aarch64-sysroot
if [ -d "$SYS/usr/lib/pkgconfig" ] && [ -d "$SYS/usr/include" ]; then
  ok "sysroot ($(du -sh "$SYS" 2>/dev/null | cut -f1))"
elif [ "$CHECK" = check ]; then
  miss "sysroot $SYS (needs a phone with the chroot installed)"
else
  echo "  pulling the sysroot from the phone ($DEV): /usr/lib, /usr/include, /usr/share/pkgconfig"
  mkdir -p "$SYS/usr"
  ln -sfn usr/lib "$SYS/lib"
  # one tar stream: shared libraries (no static archives / python / firmware), headers, .pc files
  A exec-out "/debug_ramdisk/su -c 'cd /data/local/tmp/chrootarch/usr && tar -cf - --exclude=\"lib/firmware\" --exclude=\"lib/python3*\" --exclude=\"*.a\" --exclude=\"lib/modules\" lib include share/pkgconfig'" \
    | tar -C "$SYS/usr" -xf -
  ok "sysroot ($(du -sh "$SYS" | cut -f1))"
fi

# Private command-line decoders for Photos' Flatpak. Refresh their library
# dependencies together with the sysroot after a distribution upgrade.
if [ ! -x "$SYS/usr/bin/magick" ] || [ ! -x "$SYS/usr/bin/dcraw_emu" ]; then
  if [ "$CHECK" = check ]; then
    miss "Photos codec tools (imagemagick and libraw)"
  else
    A exec-out "/debug_ramdisk/su -c 'cd /data/local/tmp/chrootarch/usr && tar -cf - bin/magick bin/dcraw_emu lib/ImageMagick-* lib/libMagick* lib/libraw.so* lib/liblqr* lib/libraqm* share/licenses/imagemagick'" \
      | tar -C "$SYS/usr" -xf -
    [ -x "$SYS/usr/bin/magick" ] && [ -x "$SYS/usr/bin/dcraw_emu" ] || miss "install imagemagick and libraw in the chroot"
  fi
fi

# 3b. packages only the cross-builds need (not part of the phone's install): in the chroot, and their
#     files in the sysroot (the Turnip build reads wayland-protocols' version from it)
BUILD_PKGS="wayland-protocols"
for p in $BUILD_PKGS; do
  if [ -f "$SYS/usr/share/pkgconfig/$p.pc" ]; then ok "$p (sysroot)"
  elif [ "$CHECK" = check ]; then miss "$p in the sysroot (run without check: installed in the phone's chroot and pulled)"
  else
    SU "chroot /data/local/tmp/chrootarch /usr/bin/env -i HOME=/root PATH=/usr/bin:/usr/sbin LANG=C.UTF-8 pacman -S --needed --noconfirm --noprogressbar $p" >/dev/null || { miss "$p: pacman in the phone's chroot failed"; continue; }
    A exec-out "/debug_ramdisk/su -c 'cd /data/local/tmp/chrootarch/usr && tar -cf - share/pkgconfig'" | tar -C "$SYS/usr" -xf -
    ok "$p (installed in the chroot, sysroot updated)"
  fi
done

# 4. rust targets / cargo-ndk
if rustup target list --installed --toolchain "$(sed -n 's/^channel = "\(.*\)"/\1/p' "$SHELL_DIR/rust-toolchain.toml")" 2>/dev/null | grep -q aarch64-unknown-linux-gnu; then
  ok "rust target aarch64-unknown-linux-gnu"
else
  miss "rust target aarch64-unknown-linux-gnu: rustup target add aarch64-unknown-linux-gnu (in enzimos-mobile-shell)"
fi
if command -v cargo-ndk >/dev/null; then ok "cargo-ndk"; else miss "cargo-ndk: cargo install cargo-ndk"; fi
if [ -f "$HOST_DIR/local.properties" ] && grep -q '^ndk.dir=' "$HOST_DIR/local.properties"; then
  ok "Android SDK / NDK in local.properties"
else
  miss "local.properties with sdk.dir= and ndk.dir= (Android SDK + NDK 27)"
fi
[ $MISSING = 0 ] && echo "toolchain complete" || echo "something is missing (above)"
