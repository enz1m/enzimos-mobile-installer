#!/bin/bash
# bridge.sh '<json>': send one command to the compositor's hardware bridge (as the shell would) and
# print the first reply line. e.g. the call screen without a real call:
#   tools/dev/bridge.sh '{"cmd":"simulate_incoming_call","number":"5550100","name":""}'
#   (Answer / Decline on a simulated call reach no real call; never place real calls)
. "$(dirname "$0")/env.sh"
[ -n "$1" ] || { echo "usage: bridge.sh '<json>'"; exit 2; }
B64=$(printf '%s' "$1" | base64 -w0)
PY='import socket,base64,sys
s=socket.socket(socket.AF_UNIX);s.connect("/androidcache/android-bridge.sock")
s.sendall(base64.b64decode(sys.argv[1])+b"\n");s.settimeout(3);b=b""
while b"\n" not in b:
    c=s.recv(65536)
    if not c: break
    b+=c
print(b.split(b"\n")[0].decode())'
PYB=$(printf '%s' "$PY" | base64 -w0)
A shell "/debug_ramdisk/su -c 'chroot /data/local/tmp/chrootarch /usr/bin/python3 -c \"import base64;exec(base64.b64decode(\\\"$PYB\\\"))\" $B64'"
