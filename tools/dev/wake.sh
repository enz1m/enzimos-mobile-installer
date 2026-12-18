#!/bin/bash
# wake.sh: wake the screen (key event, no taps) and get past the lock by restarting enzimos-mobile (dev only)
. "$(dirname "$0")/env.sh"
if [[ $# -gt 1 || ( $# -eq 1 && $1 != --keep-session ) ]]; then
  echo "Usage: $0 [--keep-session]" >&2
  exit 2
fi
A shell input keyevent KEYCODE_WAKEUP || exit 1
sleep 0.8
# For lock screen and notification tests, keep the running shell and unlock by hand.
if [[ ${1:-} == --keep-session ]]; then
  exec bash "$(dirname "$0")/awake.sh"
fi
# the shell starts locked when a PIN is set; this one-shot marker (under a minute old, removed by the
# shell) gives the restarted shell one unlocked start (dev only)
A shell '/debug_ramdisk/su -c "touch /data/local/tmp/chrootarch/tmp/enzimos-dev-unlock; killall -9 enzimos-mobile"'; sleep 4
bash "$(dirname "$0")/awake.sh" | tail -1
echo "NOTE: enzimos-mobile was restarted - HOME is in front now. Screenshot and look before any tap."
