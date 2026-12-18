#!/bin/bash
# Cross-build a test-only launcher and run the negative tests under an app uid.
set -euo pipefail
. "$(dirname "$0")/env.sh"
: "${ENZ_DEVICE:?set the target phone}"
local_dir=$(mktemp -d "$SCRATCH/confine.XXXXXXXX")
stage=/data/local/tmp/${local_dir##*/}
chroot_dir=/data/local/tmp/chrootarch
remote=/var/${local_dir##*/}
trap 'rm -rf "$local_dir"; SU "rm -rf $stage $chroot_dir$remote"' EXIT
cc=("$SCRATCH/aarch64-cc.sh" -O2 -Wall -Wextra -Werror -idirafter "$SCRATCH/aarch64-sysroot/usr/include")
"${cc[@]}" -DCONFINE_TEST "$ROOT/tools/confine/enzimos-confine.c" -L"$SCRATCH/aarch64-sysroot/usr/lib" -lseccomp -o "$local_dir/launcher"
"${cc[@]}" "$ROOT/tools/confine/probe.c" -pthread -o "$local_dir/probe"
A push "$local_dir" "$stage" >/dev/null
SU "mv $stage $chroot_dir$remote && chmod 755 $chroot_dir$remote $chroot_dir$remote/*"
SU "chroot $chroot_dir /usr/bin/env PATH=/usr/bin CONFINE_LEAK=1 /usr/bin/runuser -u enzimos -- /bin/sh -c 'cd $remote && ./launcher - - - ./probe 9</dev/null'"

# Use the installed runtime with a disposable /app. No user media or app
# executable is opened. Check both the filter and the mandatory dependency.
if [ "${1:-}" = --flatpak ]; then
    files="$local_dir/app"
    mkdir -p "$files/bin" "$files/libexec"
    cp "$SCRATCH/enzim-services-target/aarch64-unknown-linux-gnu/release/enzimos-confine" "$files/bin/enzimos-confine"
    "${cc[@]}" -DCONFINE_GUARD "$ROOT/tools/confine/probe.c" -pthread -o "$files/libexec/guarded-ffprobe"
    "${cc[@]}" -fPIC -shared "$ROOT/tools/confine/guard.c" -L"$SCRATCH/aarch64-sysroot/usr/lib" -lseccomp -o "$files/libexec/enzimos-guard.so"
    patchelf --add-needed /app/libexec/enzimos-guard.so "$files/libexec/guarded-ffprobe"
    A push "$files" "$stage" >/dev/null
    SU "mv $stage $chroot_dir$remote/app && chmod -R a+rX $chroot_dir$remote/app"
    run_guard() {
        SU "chroot $chroot_dir /usr/bin/env PATH=/usr/bin /usr/bin/runuser -u enzimos -- /usr/bin/env XDG_RUNTIME_DIR=/run/user/5900 flatpak run --user --app-path=$remote/app --command=sh --nofilesystem=host:reset dev.enzim.Photos -ec 'CONFINE_LEAK=1 /app/bin/enzimos-confine - - - /usr/bin/ffprobe 9</dev/null'"
    }
    run_guard
    SU "rm $chroot_dir$remote/app/libexec/enzimos-guard.so"
    if result=$(run_guard 2>&1) || [[ $result != *enzimos-guard.so* ]]; then
        echo "Expected loader failure without enzimos-guard.so" >&2
        exit 1
    fi
    echo "PASS: missing Flatpak guard stops the decoder"
fi
