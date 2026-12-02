#!/bin/bash
# wipe_install.sh --yes: take an enzUI install off the phone completely, to test the installer from zero
# (dev only; everything in the Linux system is deleted, nothing is backed up).
#   1. no call going on (else it stops)
#   2. the Magisk module marked for removal (its uninstall.sh runs at the next boot: it unlinks the
#      storage folders and gives the launcher, Phone and SMS roles back), the app disabled
#   3. everything running in the chroot stopped (the shell's supervisor first, it restarts things)
#   4. the phone's folders unlinked and every mount under the chroot unmounted: the rootfs is only
#      deleted when nothing is mounted in it any more (rm -rf through a bind mount would delete
#      the phone's photos and downloads)
#   5. restart (the module goes), then the app uninstalled
# Android's own data, internal storage, Magisk and root stay.
. "$(dirname "$0")/env.sh"
[ "${1:-}" = --yes ] || { echo "usage: $0 --yes   (deletes the phone's enzUI install, nothing is backed up)"; exit 1; }
if A shell 'dumpsys telephony.registry' | grep mCallState | grep -v 'mCallState=0' >/dev/null; then
  echo "a call is going on: not now"; exit 1
fi
T=$(mktemp)
cat > "$T" <<'EOF'
R=/data/local/tmp/chrootarch
M=/data/adb/modules/enzui-mobile-os
# (a module installed again since the last boot waits in modules_update and would replace the
# marked one at boot, removal flag and all)
rm -rf /data/adb/modules_update/enzui-mobile-os
[ -d $M ] && touch $M/remove && echo "module marked for removal"
pm disable-user --user 0 com.example.compositorapp >/dev/null 2>&1 && echo "app disabled"
# what starts things in the chroot again goes first: every shell supervisor (it restarts the shell, which
# starts the session bus and PulseAudio; one per app start, the pid file names only the last) and the
# app's root helpers (app_process: AppStream, PrivacyWatcher, …), which outlive the app
for p in /proc/[0-9]*; do
  c=$(tr '\0' ' ' < $p/cmdline 2>/dev/null) || continue
  case $c in *enzui-shell-supervisor*|*com.example.compositorapp.*) kill -9 ${p#/proc/} 2>/dev/null;; esac
done
for i in 1 2 3 4; do
  for p in /proc/[0-9]*; do
    case $(readlink $p/root 2>/dev/null) in $R|$R/*) kill -9 ${p#/proc/} 2>/dev/null;; esac
  done
  sleep 1
done
left=0; for p in /proc/[0-9]*; do case $(readlink $p/root 2>/dev/null) in $R|$R/*) left=$((left+1));; esac; done
[ $left = 0 ] || { echo "still $left processes in the chroot: stopping"; exit 1; }
[ -f $M/unlink-storage.sh ] && sh $M/unlink-storage.sh $R >/dev/null 2>&1
for i in 1 2 3 4; do
  for m in $(grep " $R" /proc/mounts | cut -d" " -f2 | sort -r); do umount $m 2>/dev/null || umount -l $m; done
done
n=$(grep -c " $R" /proc/mounts)
[ "$n" = 0 ] || { echo "still mounted under the chroot, not deleting:"; grep " $R" /proc/mounts; exit 1; }
rm -rf $R && echo "Linux system deleted"
rm -f /data/local/tmp/enzui-install.done /data/local/tmp/enzui-shell-supervisor.pid /data/local/tmp/phone-shell.log /data/local/tmp/phone-shell.prev.log /data/local/tmp/enzui-boot.log
df -h /data | tail -1
EOF
A push "$T" /data/local/tmp/enzui-wipe.sh >/dev/null && rm -f "$T"
A shell '/debug_ramdisk/su -c "sh /data/local/tmp/enzui-wipe.sh; s=\$?; rm -f /data/local/tmp/enzui-wipe.sh; exit \$s"' || exit 1
echo "restarting (the module is removed at boot)"
# awake while plugged in through the restart (asleep, the phone can drop off USB and this would wait for ever)
STAYON=$(A shell settings get global stay_on_while_plugged_in | tr -d '\r')
A shell "svc power stayon true" >/dev/null 2>&1
A reboot
sleep 20
i=0
until [ "$(A shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; do
  case $DEV in *:*) adb connect "$DEV" >/dev/null 2>&1 || true;; esac
  i=$((i + 1)); [ $i -gt 75 ] && { echo "the phone isn't back after 5 minutes: is it on, unlocked, still on USB / Wi-Fi?"; exit 1; }
  sleep 4
done
A shell "settings put global stay_on_while_plugged_in ${STAYON:-0}" >/dev/null 2>&1
sleep 5
A uninstall com.example.compositorapp >/dev/null 2>&1 && echo "app uninstalled"
A shell '/debug_ramdisk/su -c "ls /data/adb/modules; pm path com.example.compositorapp; cmd role get-role-holders android.app.role.SMS"'
echo "wiped"
