#!/bin/bash
set -eu
. "$(dirname "$0")/env.sh"
dest="$SCRATCH/enzim-services-target/aarch64-unknown-linux-gnu/release"
mkdir -p "$dest"
"$SCRATCH/aarch64-cc.sh" -O2 -Wall -Wextra -Werror -idirafter "$SCRATCH/aarch64-sysroot/usr/include" \
    "$ROOT/tools/confine/enzimos-confine.c" -L"$SCRATCH/aarch64-sysroot/usr/lib" -lseccomp -o "$dest/enzimos-confine"
