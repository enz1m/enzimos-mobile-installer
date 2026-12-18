#!/bin/bash
# Add the runtime's FFmpeg executables with a required, absolute ELF dependency.
# Do not use LD_PRELOAD: a missing preload is only a warning.
set -euo pipefail
. "$(dirname "$0")/../dev/env.sh"
rt=$1 files=$2
dest=$SCRATCH/enzim-services-target/aarch64-unknown-linux-gnu/release
install -Dm755 "$dest/enzimos-confine" "$files/bin/enzimos-confine"
mkdir -p "$files/libexec"
"$SCRATCH/aarch64-cc.sh" -O2 -Wall -Wextra -Werror -fPIC -shared \
    -idirafter "$SCRATCH/aarch64-sysroot/usr/include" "$ROOT/tools/confine/guard.c" \
    -L"$SCRATCH/aarch64-sysroot/usr/lib" -lseccomp -o "$files/libexec/enzimos-guard.so"
tools=(ffmpeg ffprobe)
if [ "$3" = photos ]; then
    python3 "$ROOT/tools/flatpak/photo_codecs.py" "$rt" "$SCRATCH/aarch64-sysroot" "$files"
    tools+=(magick dcraw_emu)
fi
for name in "${tools[@]}"; do
    target="$files/libexec/guarded-$name"
    case $name in ffmpeg|ffprobe) install -m755 "$rt/bin/$name" "$target";; esac
    patchelf --add-needed /app/libexec/enzimos-guard.so "$target"
    patchelf --print-needed "$target" | grep -Fx /app/libexec/enzimos-guard.so >/dev/null
done
