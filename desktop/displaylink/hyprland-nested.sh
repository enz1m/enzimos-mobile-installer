#!/bin/bash
# The desktop session on the phone by hand: installs the latest desktop-session.sh and runs it.
#   desktop/displaylink/hyprland-nested.sh auto | start | shell | run <app> | stop | status
# (desktop mode runs `auto` itself when a monitor appears; see desktop-session.sh)
set -euo pipefail
cd "$(dirname "$0")/../.."
. tools/dev/env.sh
T=/data/local/tmp/chrootarch/opt/displaylink/desktop-session.sh
A push desktop/displaylink/desktop-session.sh /data/local/tmp/desktop-session.sh >/dev/null
SU "mkdir -p /data/local/tmp/chrootarch/opt/displaylink && mv /data/local/tmp/desktop-session.sh $T && chmod 755 $T"
A shell "/debug_ramdisk/su -c 'sh $T ${*:-status}'"
