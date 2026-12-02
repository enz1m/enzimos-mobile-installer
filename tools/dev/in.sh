#!/bin/bash
# in.sh <adb input args…>: `adb shell input …` only while the screen is on (never tap a sleeping
# phone: a tap on a dark screen lands on whatever wakes up). e.g. in.sh tap 540 1200
. "$(dirname "$0")/env.sh"
bash "$(dirname "$0")/awake.sh" >/dev/null 2>&1 || { echo "SCREEN ASLEEP - input refused"; exit 1; }
A shell input "$@"
