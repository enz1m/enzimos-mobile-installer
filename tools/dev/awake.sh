#!/bin/bash
# exit 1 unless the screen is on (never tap a sleeping phone)
. "$(dirname "$0")/env.sh"
A shell dumpsys power > "${TMPDIR:-/tmp}/enzui_pw_chk.txt" 2>/dev/null
grep -q "mWakefulness=Awake" "${TMPDIR:-/tmp}/enzui_pw_chk.txt" || { echo "SCREEN NOT AWAKE - stopping"; exit 1; }
