#!/bin/bash
# collect_logs.sh: gather what a bug report needs from the phone into build/logs-<time>.tar.gz
#   enzimos-mobile log (+ the previous session's), the module's boot log, the browser log, logcat, kernel
#   and Android versions, the installed components' dates and sizes, the roles, free space.
# Logs can hold personal things (notification titles, contact names in logcat, Wi-Fi names): read the
# archive before sending it anywhere.
. "$(dirname "$0")/dev/env.sh"
STAMP=$(date +%Y%m%d-%H%M%S)
OUT="$ROOT/build/logs-$STAMP"
mkdir -p "$OUT"
D=/data/local/tmp/chrootarch
SU "cat /data/local/tmp/enzimos-mobile.log" > "$OUT/enzimos-mobile.log" 2>&1
SU "cat /data/local/tmp/enzimos-mobile.prev.log" > "$OUT/enzimos-mobile.prev.log" 2>&1
SU "cat /data/local/tmp/enzimos-boot.log" > "$OUT/enzimos-boot.log" 2>&1
SU "cat $D/tmp/browser.log" > "$OUT/browser.log" 2>&1
A logcat -d -b main,system,crash > "$OUT/logcat.txt" 2>&1
A logcat -d -b crash > "$OUT/logcat-crash.txt" 2>&1
{
  echo "collected: $STAMP"
  echo "android: $(A shell getprop ro.build.version.release) ($(A shell getprop ro.lineage.version))"
  echo "device: $(A shell getprop ro.product.model)"
  echo "kernel: $(A shell uname -r)"
  echo "selinux: $(A shell getenforce)"
  echo "app: $(A shell dumpsys package dev.enzim.mobile | grep -m1 lastUpdateTime | xargs)"
  echo "module: $(SU "cat /data/adb/modules/enzimos-mobile/module.prop" | grep -E '^(version|versionCode)=' | xargs)"
  echo "roles: dialer=$(A shell cmd role get-role-holders android.app.role.DIALER) sms=$(A shell cmd role get-role-holders android.app.role.SMS) home=$(A shell cmd role get-role-holders android.app.role.HOME)"
  echo; echo "binaries (date, bytes):"
  A shell "/debug_ramdisk/su -c 'cd $D/usr/local/bin && for f in *; do test -f \$f && echo \$(stat -c %y \$f | cut -c1-19) \$(stat -c %s \$f) \$f; done'"
  echo; echo "free space:"; A shell df -h /data
  echo; echo "processes:"; A shell "ps -A -o PID,ETIME,STAT,ARGS" | grep -E "enzimos-mobile|enzim|dev.enzim.mobile|-app\$|enz-" | grep -v grep
} > "$OUT/versions.txt" 2>&1
tar -C "$ROOT/build" -czf "$OUT.tar.gz" "logs-$STAMP" && rm -rf "$OUT"
echo "$OUT.tar.gz ($(du -h "$OUT.tar.gz" | cut -f1)) — read it before sharing: logs can hold personal details"
