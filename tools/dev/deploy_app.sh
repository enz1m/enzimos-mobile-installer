#!/bin/bash
# Install APK live + into magisk module path, update zip, restart
. "$(dirname "$0")/env.sh"
# Restart just the host process. A package force-stop discards WindowManager's keyguard
# binding until reboot, leaving Android stuck at its last reported lock state.
APK=$HOST_DIR/android/build/outputs/apk/release/app-release.apk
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
A shell '/debug_ramdisk/su -c "cp /data/local/tmp/CompositorApp.apk /data/adb/modules/enzui-mobile-os/system/priv-app/CompositorApp/CompositorApp.apk && chmod 644 /data/adb/modules/enzui-mobile-os/system/priv-app/CompositorApp/CompositorApp.apk; kill -9 \$(pidof dev.enzim.mobile) 2>/dev/null; killall -9 phone-shell 2>/dev/null; sleep 0.5; am start -n dev.enzim.mobile/.CompositorActivity >/dev/null"'
# the module's privileged-permission list: a change takes a reboot, with Android's package cache
# cleared (else the installed update keeps the grants it got from the old system copy)
PERMS=$HOST_DIR/magisk_module/system/etc/permissions/privapp-permissions-enzim-mobile.xml
MOD_PERMS=/data/adb/modules/enzui-mobile-os/system/etc/permissions/privapp-permissions-enzim-mobile.xml
if [ "$(A shell "/debug_ramdisk/su -c 'sha1sum $MOD_PERMS'" | cut -d' ' -f1)" != "$(sha1sum "$PERMS" | cut -d' ' -f1)" ]; then
    A push "$PERMS" /data/local/tmp/privapp.xml >/dev/null
    A shell "/debug_ramdisk/su -c 'cp /data/local/tmp/privapp.xml $MOD_PERMS && chmod 644 $MOD_PERMS && rm /data/local/tmp/privapp.xml && rm -rf /data/system/package_cache/*'"
    echo "deploy_app: privileged permissions changed - reboot the phone for them (adb reboot)"
fi
# the module's boot scripts (they run at the next boot)
for f in post-fs-data.sh service.sh uninstall.sh; do
    [ -f "$HOST_DIR/magisk_module/$f" ] || continue
    M=/data/adb/modules/enzui-mobile-os/$f
    if [ "$(A shell "/debug_ramdisk/su -c 'sha1sum $M 2>/dev/null'" | cut -d' ' -f1)" != "$(sha1sum "$HOST_DIR/magisk_module/$f" | cut -d' ' -f1)" ]; then
        A push "$HOST_DIR/magisk_module/$f" /data/local/tmp/enzui-$f >/dev/null
        A shell "/debug_ramdisk/su -c 'cp /data/local/tmp/enzui-$f $M && chmod 755 $M && rm /data/local/tmp/enzui-$f'"
        echo "deploy_app: module $f updated (takes effect at the next boot)"
    fi
done
# The early boot hook mounts the framework overlay only when it hides SystemUI.
A push "$HOST_DIR/magisk_module/system/etc/EnzFramework.apk" /data/local/tmp/EnzFramework.apk >/dev/null
A shell '/debug_ramdisk/su -c "chmod 644 /data/local/tmp/EnzFramework.apk && mv /data/local/tmp/EnzFramework.apk /data/adb/modules/enzui-mobile-os/system/etc/EnzFramework.apk && chown 0:0 /data/adb/modules/enzui-mobile-os/system/etc/EnzFramework.apk"'
if ! A shell pm path com.android.systemui 2>/dev/null | grep -q '^package:'; then
    echo "deploy_app: reboot to load the framework overlay and rebind Android's keyguard after replacing the APK"
fi
echo deployed app
