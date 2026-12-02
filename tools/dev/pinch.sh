#!/bin/bash
# pinch.sh cx cy d0 d1 [ms] [angle]: a real two-finger pinch (tools/dev/device/pinch.py) at (cx, cy) in
# screen pixels, fingers from d0 to d1 px apart (d1 > d0 zooms in). Refuses on a sleeping screen.
. "$(dirname "$0")/env.sh"
bash "$(dirname "$0")/awake.sh" >/dev/null 2>&1 || { echo "SCREEN ASLEEP - pinch refused"; exit 1; }
A push "$(dirname "$0")/device/pinch.py" /data/local/tmp/chrootarch/tmp/enz-pinch.py >/dev/null 2>&1 || {
  A push "$(dirname "$0")/device/pinch.py" /data/local/tmp/enz-pinch.py >/dev/null
  SU "mv /data/local/tmp/enz-pinch.py /data/local/tmp/chrootarch/tmp/enz-pinch.py"; }
SU "chroot /data/local/tmp/chrootarch /usr/bin/python3 /tmp/enz-pinch.py $*"
