#!/bin/bash
# demo.sh on [SET] | data SET | off: demo mode for screen recordings (marketing). On: the compositor serves the made-up
# calls, texts, contacts and notifications in tools/dev/demo/demo-data.json instead of the phone's
# (and swallows calls / texts / mark-read), the shell drops its own Linux notifications, and apps it
# launches get a scratch data / state / cache (~/.cache/enzimos-demo; Flatpak apps: ~/.var/app/<id>/demo; their
# config, so the theme, stays).
# The phone's own data is never touched. Off: all back. Restarts phoned, Messages and the shell.
. "$(dirname "$0")/env.sh"
SH=/data/user_de/0/dev.enzim.mobile/files/shared
CH=/data/local/tmp/chrootarch
# SET: tools/dev/demo/<SET>.json (default demo-data; seed = all read except the newest text, no
# notifications; calm = one notification). "data SET" swaps it live: the apps hear of a new text.
SET=${2:-demo-data}
case "${1:-}" in
data)
    A push "$(dirname "$0")/demo/$SET.json" /data/local/tmp/demo-data.json >/dev/null || exit 1
    SU "cp /data/local/tmp/demo-data.json $SH/demo-data.json && chmod 644 $SH/demo-data.json && rm -f /data/local/tmp/demo-data.json"
    bash "$(dirname "$0")/bridge.sh" '{"cmd":"demo_refresh"}' >/dev/null
    echo "demo data: $SET"; exit 0 ;;
on)
    A push "$(dirname "$0")/demo/hide-apps.txt" /data/local/tmp/demo-hide-apps >/dev/null || exit 1
    SU "cp /data/local/tmp/demo-hide-apps $SH/demo-hide-apps && chmod 644 $SH/demo-hide-apps && rm -f /data/local/tmp/demo-hide-apps"
    A push "$(dirname "$0")/demo/$SET.json" /data/local/tmp/demo-data.json >/dev/null || exit 1
    SU "cp /data/local/tmp/demo-data.json $SH/demo-data.json && chmod 644 $SH/demo-data.json && rm -f /data/local/tmp/demo-data.json
        rm -rf $CH/root/.cache/enzimos-demo $CH/tmp/enzimos-demo $CH/home/enzimos/.var/app/*/demo; touch $SH/demo-mode; chmod 644 $SH/demo-mode"
    # the apps' demo home: the shell's wallpapers as photos, sample documents
    D=$CH/root/.cache/enzimos-demo/home
    A push "$(dirname "$0")/demo/home" /data/local/tmp/demo-home >/dev/null
    A shell mkdir -p /data/local/tmp/demo-home/Pictures
    for f in "$SHELL_DIR"/assets/wallpapers/*[!b].jpg; do A push "$f" /data/local/tmp/demo-home/Pictures/ >/dev/null; done
    SU "mkdir -p $D && cp -r /data/local/tmp/demo-home/. $D/ && mkdir -p $D/Music $D/Videos $D/DCIM && cp $D/Pictures/*.jpg $D/DCIM/ && rm -rf /data/local/tmp/demo-home && chmod 700 $CH/root/.cache/enzimos-demo" ;;
off)
    SU "rm -f $SH/demo-mode $SH/demo-data.json $SH/demo-hide-apps; rm -rf $CH/root/.cache/enzimos-demo $CH/tmp/enzimos-demo $CH/home/enzimos/.var/app/*/demo" ;;
*) echo "usage: demo.sh on|off"; exit 2 ;;
esac
# cached lists: phoned (its own lists) and Messages (its snapshot) start over; the shell restarts
# (its Linux notifications are in memory) unlocked once, like wake.sh
SU "killall enzimos-phoned enzim-messages 2>/dev/null; touch $CH/tmp/enzimos-dev-unlock; killall -9 enzimos-mobile" ; sleep 5
echo "demo mode $1${2:+ ($2)}"
