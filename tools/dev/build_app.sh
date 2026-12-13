#!/bin/bash
# Build CompositorApp APK (Rust + Java): the workspace's enzimos-mobile-host
. "$(dirname "$0")/env.sh"
cd "$HOST_DIR" || exit 1
# the Rust part builds against the workspace's Smithay (ENZ_LOCAL_FORKS); the lockfile is restored
# (gradle runs cargo: the patch goes in a cargo config next to the crate, removed afterwards)
LOCK=android/src/main/rust/Cargo.lock; CFG=android/src/main/rust/.cargo/config.toml
cp $LOCK "$SCRATCH/compositor-Cargo.lock.orig"
if [ "$ENZ_LOCAL_FORKS" = 1 ] && [ -f "$SMITHAY_DIR/Cargo.toml" ] && [ ! -e $CFG ]; then
  mkdir -p "$(dirname $CFG)"
  printf '[patch."https://github.com/enz1m/enzim-smithay.git"]\nsmithay = { path = "%s" }\n' "$SMITHAY_DIR" > $CFG
  trap 'cp "$SCRATCH/compositor-Cargo.lock.orig" $LOCK; rm -f $CFG; rmdir "$(dirname $CFG)" 2>/dev/null' EXIT
else
  trap 'cp "$SCRATCH/compositor-Cargo.lock.orig" $LOCK' EXIT
fi
rm -rf android/build/intermediates/merged_jni_libs android/build/intermediates/merged_native_libs android/build/intermediates/stripped_native_libs
log=$(mktemp -p "${SCRATCH:-$HOME/.cache}" build_app.XXXXXX.log)
if ! ./gradlew assembleRelease -q >"$log" 2>&1; then
  # don't let a Java/Gradle failure pass silently with the previous APK still in place
  grep -E "error:|FAILED|What went wrong" -A3 "$log" | head -40
  echo "BUILD FAILED (full log: $log)"
  exit 1
fi
rm -f "$log"
ls -la "$HOST_DIR/android/build/outputs/apk/release/app-release.apk"
install -Dm644 framework-overlay/build/outputs/apk/release/framework-overlay-release.apk \
    magisk_module/system/etc/EnzFramework.apk || exit 1
install -Dm644 keyguard/build/outputs/apk/release/keyguard-release.apk \
    magisk_module/system/app/EnzKeyguard/EnzKeyguard.apk
