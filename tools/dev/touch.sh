#!/bin/bash
# touch.sh "down X Y; hold MS; move X Y MS; flick X Y MS; up": a finger path on the real touchscreen at ~120 Hz
# (tools/dev/touch.py; physical px). Only on an awake, unlocked phone (awake.sh first).
. "$(dirname "$0")/env.sh"
[ -n "$1" ] || { echo 'usage: touch.sh "down X Y; hold MS; move X Y MS; up"'; exit 2; }
# never on a sleeping screen (as in.sh / pinch.sh)
bash "$(dirname "$0")/awake.sh" >/dev/null || { echo "SCREEN ASLEEP - touch refused"; exit 1; }
size=$(A shell wm size | awk -F'[ x]' '/size/ {w = $(NF - 1); h = $NF} END {print w, h}' | tr -d '\r')
A push "$(dirname "$0")/touch.py" /data/local/tmp/chrootarch/tmp/enz-touch.py >/dev/null
SU "/system/bin/chroot /data/local/tmp/chrootarch /usr/bin/python3 /tmp/enz-touch.py '$1' $size"
