#!/bin/bash
# Install APK live + into magisk module path, update zip, restart
. "$(dirname "$0")/env.sh"
APK=$HOST_DIR/android/build/outputs/apk/debug/app-debug.apk
mkdir -p "$ROOT/build" "$HOST_DIR/magisk_module/system/priv-app/CompositorApp"
cp "$APK" "$HOST_DIR/magisk_module/system/priv-app/CompositorApp/CompositorApp.apk"
(cd "$HOST_DIR/magisk_module" && rm -f "$ROOT/build/enzui-mobile-os.zip" && zip -qr "$ROOT/build/enzui-mobile-os.zip" .)
# reinstalling / restarting the app restarts phone-shell, which starts locked when a PIN is set:
# one unlocked start for the developer (one-shot marker, see shell lockscreen::dev_unlock_marker)
A shell '/debug_ramdisk/su -c "touch /data/local/tmp/chrootarch/tmp/enzui-dev-unlock"'
# a failed install (e.g. /data nearly full) stops here, instead of scrolling by while the restart
# below runs the old APK
out=$(A install -r "$APK" 2>&1)
if ! grep -q '^Success' <<<"$out"; then
    echo "$out" | grep -E 'failed|Exception|Caused by' | head -3
    echo "deploy_app: install FAILED (free /data: $(A shell df -h /data | tail -1 | awk '{print $4}')) - nothing restarted" >&2
    exit 1
fi
echo Success
A push "$APK" /data/local/tmp/CompositorApp.apk >/dev/null
A shell '/debug_ramdisk/su -c "cp /data/local/tmp/CompositorApp.apk /data/adb/modules/enzui-mobile-os/system/priv-app/CompositorApp/CompositorApp.apk && chmod 644 /data/adb/modules/enzui-mobile-os/system/priv-app/CompositorApp/CompositorApp.apk; am force-stop com.example.compositorapp; killall -9 phone-shell 2>/dev/null; sleep 0.5; am start -n com.example.compositorapp/.CompositorActivity >/dev/null"'
echo deployed app
