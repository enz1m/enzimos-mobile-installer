#!/bin/bash
# wake.sh: wake the screen (key event, no taps) and get past the lock by restarting phone-shell (dev only)
. "$(dirname "$0")/env.sh"
A shell input keyevent KEYCODE_WAKEUP; sleep 0.8
# the shell starts locked when a PIN is set; this one-shot marker (under a minute old, removed by the
# shell) gives the restarted shell one unlocked start (dev only)
A shell '/debug_ramdisk/su -c "touch /data/local/tmp/chrootarch/tmp/enzui-dev-unlock; killall -9 phone-shell"'; sleep 4
bash "$(dirname "$0")/awake.sh" | tail -1
echo "NOTE: phone-shell was restarted - HOME is in front now. Screenshot and look before any tap."
