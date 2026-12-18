#!/bin/bash
# demo_take.sh NAME SECONDS STEPS...: one screen recording for marketing (use with demo.sh on).
# Records 1080x2400 while the steps run, pulls it to ~/Videos/enzimos-demo/NAME.mp4 (none left on
# the phone). A step is "tap X Y", "drag X1 Y1 X2 Y2 MS", "wait S", "home" (bottom-edge swipe),
# "demo SET" (swap the demo data live, e.g. a text arriving), "key KEYCODE_…" (a key event, e.g. SLEEP / WAKEUP), "type TEXT" (taps on the on-screen keyboard) or "input TEXT" (committed to the focused app; \n = Enter).
. "$(dirname "$0")/env.sh"
name=$1 secs=$2; shift 2
OUT=${DEMO_OUT:-$HOME/Videos/enzimos-demo}
mkdir -p "$OUT"
bash "$(dirname "$0")/awake.sh" >/dev/null || { echo "SCREEN ASLEEP - not recording"; exit 1; }
A shell "screenrecord --size 1080x2400 --bit-rate 20000000 --time-limit $secs /sdcard/demo_$name.mp4" &
rec=$!
sleep 1.2
T="$(dirname "$0")/touch.sh"
for step in "$@"; do
    set -- $step
    case $1 in
        tap) bash "$T" "down $2 $3; hold 60; up" >/dev/null ;;
        drag) bash "$T" "down $2 $3; move $4 $5 $6; up" >/dev/null ;;
        # the app switcher (the bridge's command; the drag-and-hold gesture is unreliable scripted)
        switcher) bash "$(dirname "$0")/bridge.sh" '{"cmd":"switcher_open"}' >/dev/null ;;
        home) bash "$T" "down 540 2390; move 540 1500 260; up" >/dev/null ;;
        wait) sleep "$2" ;;
        demo) bash "$(dirname "$0")/demo.sh" data "$2" >/dev/null ;;
        key) A shell input keyevent "$2" ;;
        type) shift; bash "$(dirname "$0")/osk_type.sh" "$*" >/dev/null 2>&1 ;;
        input) shift; bash "$(dirname "$0")/bridge.sh" "$(python3 -c 'import json,sys; print(json.dumps({"cmd":"input_text","text":sys.argv[1].replace("\\n","\n")}))' "$*")" >/dev/null ;;
    esac
done
wait $rec
A pull "/sdcard/demo_$name.mp4" "$OUT/$name.mp4" >/dev/null && A shell rm -f "/sdcard/demo_$name.mp4"
echo "$OUT/$name.mp4"
