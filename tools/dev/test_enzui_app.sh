#!/usr/bin/env bash
# test_enzui_app.sh <app dir> [filter]: cross-build an enzim app's unit tests (as build_enzui_app.sh
# builds the app) and run them in the phone's chroot, as root by default. The apps themselves run as
# enzui (ENZ_TEST_USER=enzimos; its shared folders are other mounts) and the browser as enzimweb
# (ENZ_TEST_USER=enzimweb); ENZ_TEST_ENV="VAR=value …" passes variables (e.g. Files'
# ENZ_MOUNT_TRASH_DIR, with filter "a_bind_mounts --include-ignored"). Tests that read fixtures from
# the source tree get them copied to the same path inside the chroot, removed afterwards.
. "$(dirname "$0")/env.sh"
APP=$(cd "${1:?app dir}" && pwd); FILTER=${2:-}
DEVDIR=$(cd "$(dirname "$0")" && pwd)
GEN="$DEVDIR/.test-build.$$.sh"  # beside build_enzui_app.sh: it finds its helpers from its own path
sed 's/^cargo build --release/cargo test --no-run --release/' "$DEVDIR/build_enzui_app.sh" > "$GEN"
LOG=$(mktemp -p "${SCRATCH:-$HOME/.cache}" test-build.XXXX.log)
bash "$GEN" "$APP" > "$LOG" 2>&1 || { grep -E "^error" -A10 "$LOG" | head -40; rm -f "$GEN"; exit 1; }
rm -f "$GEN"
BIN=$(grep -o '/[^ )]*/deps/[^ )]*' "$LOG" | grep -v '\.d$' | head -1); rm -f "$LOG"
[ -x "$BIN" ] || { echo "no test binary"; exit 1; }
D=/data/local/tmp/chrootarch
A push "$BIN" /data/local/tmp/enz-apptest >/dev/null
# Paths the tests expect from the build machine: the fixtures in the source tree and cargo's
# CARGO_TARGET_TMPDIR (<target>/tmp, enzui-test-support's scratch). Only paths that don't exist in the
# chroot are made, from their top-most missing folder, and that folder is removed afterwards.
TARGET_DIR=$(dirname "$(dirname "$(dirname "$(dirname "$BIN")")")")
FIX=""
make_path() { # make_path <chroot path> [<local dir to copy in>]
  SU "[ ! -e $D$1 ]" || { echo "$1 exists inside the chroot: left alone"; return 1; }
  local top=$1; while SU "[ ! -e $D$(dirname "$top") ]"; do top=$(dirname "$top"); done
  if [ -n "${2:-}" ]; then
    A push "$2" /data/local/tmp/enz-copy >/dev/null
    SU "mkdir -p $D$(dirname "$1") && mv /data/local/tmp/enz-copy $D$1"
  else
    SU "mkdir -p $D$1"
  fi
  SU "chmod -R a+rwX $D$top"
  FIX="$FIX rm -rf $D$top;"
}
[ -d "$APP/tests/fixtures" ] && make_path "$APP/tests/fixtures" "$APP/tests/fixtures"
make_path "$TARGET_DIR/tmp"
# and the binary where cargo put it (the scratch helper checks it runs from a target deps folder)
make_path "$(dirname "$BIN")" || exit 1
SU "mv /data/local/tmp/enz-apptest $D$BIN && chmod 755 $D$BIN"
U=${ENZ_TEST_USER:-root}
SU "chroot $D /usr/bin/runuser -u $U -- /usr/bin/env -i HOME=/tmp/enz-apptest-home TMPDIR=/tmp PATH=/usr/bin ${ENZ_TEST_ENV:-} /usr/bin/timeout 600 $BIN $FILTER 2>&1; rm -rf $D/tmp/enz-apptest-home; $FIX true"
