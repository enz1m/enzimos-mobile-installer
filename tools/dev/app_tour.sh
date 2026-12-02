#!/bin/bash
# app_tour.sh PREFIX [app ...]  → build/shots/PREFIX-<app>.png (+ _s): each enzim app opened as the shell
# opens it, screenshotted after it settles, closed again. No taps. Apps: names from installer/apps.tsv
# (default: all). The phone must be awake; a locked / asleep phone is woken with tools/dev/wake.sh.
. "$(dirname "$0")/env.sh"
PREFIX=${1:?prefix}; shift
APPS=${*:-$(awk -F'\t' '!/^#/ && NF {print $1}' "$ROOT/installer/apps.tsv")}
awake() { A shell dumpsys power | grep "mWakefulness=Awake" >/dev/null; }
for app in $APPS; do
  LINE=$(awk -F'\t' -v a="$app" '$1 == a' "$ROOT/installer/apps.tsv")
  [ -n "$LINE" ] || { echo "unknown app $app"; continue; }
  IFS=$'\t' read -r _ BIN _ _ _ _ _ EXEC <<< "$LINE"
  awake || { bash "$(dirname "$0")/wake.sh" >/dev/null; sleep 4; }
  bash "$(dirname "$0")/launch_app.sh" "${EXEC:-/usr/local/bin/$BIN}" >/dev/null
  sleep "${TOUR_WAIT:-6}"
  bash "$(dirname "$0")/shot.sh" "$PREFIX-$app" >/dev/null && echo "$PREFIX-$app"
  [ -n "${TOUR_KEEP:-}" ] || A shell "/debug_ramdisk/su -c 'pkill -x ${BIN:0:15}'" >/dev/null 2>&1
  sleep 1
done
