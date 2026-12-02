#!/bin/bash
# osk_type.sh "text"  -> types lowercase letters, digits-free text, space, '.', ',', '/', '-' on the
# enzUI on-screen keyboard (it must already be open). Special words: {enter} {back} {esc} {tab}
# Coordinates are the key centres of the 1080x2400 screen (3x of the 360 dp layout), measured from
# screenshots; `adb shell input text` does NOT reach the shell, and hand-computed taps were the
# main source of mis-typed test input.
. "$(dirname "$0")/env.sh"
declare -A K=(
  [q]="63 1815"  [w]="168 1815" [e]="276 1815" [r]="381 1815" [t]="486 1815"
  [y]="594 1815" [u]="699 1815" [i]="804 1815" [o]="909 1815" [p]="1014 1815"
  [a]="108 1950" [s]="213 1950" [d]="324 1950" [f]="432 1950" [g]="540 1950"
  [h]="648 1950" [j]="756 1950" [k]="864 1950" [l]="972 1950"
  [z]="216 2079" [x]="324 2079" [c]="432 2079" [v]="540 2079" [b]="648 2079"
  [n]="756 2079" [m]="864 2079"
  [" "]="528 2211" [","]="243 2211" ["."]="822 2211"
  ["/"]="276 1704" ["-"]="381 1704"
  [enter]="975 2208" [back]="990 2079" [esc]="63 1704" [tab]="168 1704"
)
s="$1"
while [ -n "$s" ]; do
  if [[ "$s" =~ ^\{([a-z]+)\}(.*)$ ]]; then
    key="${BASH_REMATCH[1]}"; s="${BASH_REMATCH[2]}"
  else
    key="${s:0:1}"; s="${s:1}"
  fi
  xy="${K[$key]}"
  if [ -z "$xy" ]; then echo "osk_type: no key for '$key'" >&2; exit 1; fi
  A shell input tap $xy
  sleep 0.25
done
