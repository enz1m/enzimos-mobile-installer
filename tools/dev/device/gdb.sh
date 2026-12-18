#!/system/bin/sh
# Runs ON THE PHONE as root: all enzimos-mobile thread backtraces (gdb in the chroot; 60 s timeout).
# adb push tools/dev/device/gdb.sh /data/local/tmp/ && adb shell su -c 'sh /data/local/tmp/gdb.sh'
mnt=/data/local/tmp/chrootarch
PID=$(pidof enzimos-mobile)
/system/bin/chroot $mnt /usr/bin/env -i HOME=/root PATH=/usr/bin timeout 60 gdb /usr/local/bin/enzimos-mobile $PID -batch -ex "set pagination off" -ex "thread apply all bt 30" 2>&1 | grep -E "^Thread|^#" | head -200
