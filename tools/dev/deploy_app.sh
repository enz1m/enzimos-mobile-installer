#!/bin/bash
# Install APK live + into magisk module path, update zip, restart
. "$(dirname "$0")/env.sh"
APK=$HOST_DIR/android/build/outputs/apk/release/app-release.apk
RELAY=$HOST_DIR/magisk_module/system/app/EnzKeyguard/EnzKeyguard.apk
OVERLAY=$HOST_DIR/magisk_module/system/etc/EnzFramework.apk
for apk in "$APK" "$RELAY" "$OVERLAY"; do
    [ -s "$apk" ] || { echo "Run build_app.sh before deploying" >&2; exit 1; }
done
mkdir -p "$ROOT/build" "$HOST_DIR/magisk_module/system/priv-app/CompositorApp"
cp "$APK" "$HOST_DIR/magisk_module/system/priv-app/CompositorApp/CompositorApp.apk"
(cd "$HOST_DIR/magisk_module" && rm -f "$ROOT/build/enzimos-mobile.zip" && zip -qr "$ROOT/build/enzimos-mobile.zip" .)
# reinstalling / restarting the app restarts enzimos-mobile, which starts locked when a PIN is set:
# one unlocked start for the developer (one-shot marker, see shell lockscreen::dev_unlock_marker)
A shell '/debug_ramdisk/su -c "touch /data/local/tmp/chrootarch/tmp/enzimos-dev-unlock"'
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
# (the module from before the enzimos names takes the new ID)
A shell "/debug_ramdisk/su -c '[ -d /data/adb/modules/enzui-mobile-os ] && [ ! -e /data/adb/modules/enzimos-mobile ] && mv /data/adb/modules/enzui-mobile-os /data/adb/modules/enzimos-mobile && sed -i s/^id=enzui-mobile-os\$/id=enzimos-mobile/ /data/adb/modules/enzimos-mobile/module.prop'" >/dev/null 2>&1
A shell '/debug_ramdisk/su -c "cp /data/local/tmp/CompositorApp.apk /data/adb/modules/enzimos-mobile/system/priv-app/CompositorApp/CompositorApp.apk && chmod 644 /data/adb/modules/enzimos-mobile/system/priv-app/CompositorApp/CompositorApp.apk; kill -9 \$(pidof dev.enzim.mobile) 2>/dev/null; killall -9 enzimos-mobile 2>/dev/null; sleep 0.5; am start -n dev.enzim.mobile/.CompositorActivity >/dev/null"'
# the module's privileged-permission list: a change takes a reboot, with Android's package cache
# cleared (else the installed update keeps the grants it got from the old system copy)
PERMS=$HOST_DIR/magisk_module/system/etc/permissions/privapp-permissions-enzim-mobile.xml
MOD_PERMS=/data/adb/modules/enzimos-mobile/system/etc/permissions/privapp-permissions-enzim-mobile.xml
if [ "$(A shell "/debug_ramdisk/su -c 'sha1sum $MOD_PERMS'" | cut -d' ' -f1)" != "$(sha1sum "$PERMS" | cut -d' ' -f1)" ]; then
    A push "$PERMS" /data/local/tmp/privapp.xml >/dev/null
    A shell "/debug_ramdisk/su -c 'cp /data/local/tmp/privapp.xml $MOD_PERMS && chmod 644 $MOD_PERMS && rm /data/local/tmp/privapp.xml && rm -rf /data/system/package_cache/*'"
    echo "deploy_app: privileged permissions changed - reboot the phone for them (adb reboot)"
fi
# the module's boot scripts (they run at the next boot)
for f in post-fs-data.sh service.sh uninstall.sh; do
    [ -f "$HOST_DIR/magisk_module/$f" ] || continue
    M=/data/adb/modules/enzimos-mobile/$f
    if [ "$(A shell "/debug_ramdisk/su -c 'sha1sum $M 2>/dev/null'" | cut -d' ' -f1)" != "$(sha1sum "$HOST_DIR/magisk_module/$f" | cut -d' ' -f1)" ]; then
        A push "$HOST_DIR/magisk_module/$f" /data/local/tmp/enzimos-$f >/dev/null
        A shell "/debug_ramdisk/su -c 'cp /data/local/tmp/enzimos-$f $M && chmod 755 $M && rm /data/local/tmp/enzimos-$f'"
        echo "deploy_app: module $f updated (takes effect at the next boot)"
    fi
done
# Replace staged system files by rename. The mounted copy stays live until the next boot.
for relative in app/EnzKeyguard/EnzKeyguard.apk etc/EnzFramework.apk; do
    src=$HOST_DIR/magisk_module/system/$relative
    dst=/data/adb/modules/enzimos-mobile/system/$relative
    if [ "$(SU "sha256sum $dst 2>/dev/null" | cut -d' ' -f1)" != "$(sha256sum "$src" | cut -d' ' -f1)" ]; then
        tmp=/data/local/tmp/${relative##*/}
        A push "$src" "$tmp" >/dev/null || exit 1
        # A rename from adb's staging directory would keep shell_data_file. PackageManager
        # can only read the mounted APK with its system file context.
        SU "mkdir -p ${dst%/*} && cp $tmp $dst.new && chmod 644 $dst.new && chcon u:object_r:system_file:s0 $dst.new && mv -f $dst.new $dst && rm -f $tmp" || exit 1
    else
        SU "chcon u:object_r:system_file:s0 $dst" || exit 1
    fi
done
if ! A shell pm path com.android.systemui 2>/dev/null | grep -q '^package:'; then
    if ! A shell pm path dev.enzim.mobile.keyguard | grep -q '^package:'; then
        echo "deploy_app: reboot to activate the keyguard relay"
    else
        for pair in "$RELAY:/system/app/EnzKeyguard/EnzKeyguard.apk" "$OVERLAY:/product/overlay/EnzFramework.apk"; do
            if [ "$(SU "sha256sum ${pair#*:} 2>/dev/null" | cut -d' ' -f1)" != "$(sha256sum "${pair%:*}" | cut -d' ' -f1)" ]; then
                echo "deploy_app: reboot to activate the updated keyguard relay and framework overlay"
                break
            fi
        done
    fi
fi
echo deployed app
