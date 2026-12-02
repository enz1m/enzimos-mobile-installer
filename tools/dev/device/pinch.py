#!/usr/bin/env python3
# pinch.py cx cy d0 d1 [ms] [angle_deg]: a real two-finger pinch on the touchscreen (kernel multitouch
# protocol B written to the touch device, so Android and the compositor see two fingers, as from a hand).
# Fingers start d0 px apart around (cx, cy) and end d1 px apart (d1 > d0: spread = zoom in).
# Runs on the phone as root (tools/dev/pinch.sh pushes and runs it). Screen must be awake.
import os, struct, sys, time, math
DEV = os.environ.get("TOUCH_DEV", "/dev/input/event5")
EV_SYN, EV_KEY, EV_ABS = 0, 1, 3
SYN_REPORT, BTN_TOUCH = 0, 0x14a
ABS_MT_SLOT, ABS_MT_TOUCH_MAJOR, ABS_MT_POSITION_X, ABS_MT_POSITION_Y, ABS_MT_TRACKING_ID = 0x2f, 0x30, 0x35, 0x36, 0x39
cx, cy, d0, d1 = (float(a) for a in sys.argv[1:5])
ms = float(sys.argv[5]) if len(sys.argv) > 5 else 400
ang = math.radians(float(sys.argv[6]) if len(sys.argv) > 6 else 90)
fd = os.open(DEV, os.O_WRONLY)
def ev(t, c, v):
    now = time.time(); s = int(now); us = int((now - s) * 1e6)
    os.write(fd, struct.pack("qqHHi", s, us, t, c, v))
def syn(): ev(EV_SYN, SYN_REPORT, 0)
def pts(d):
    dx, dy = math.cos(ang) * d / 2, math.sin(ang) * d / 2
    return [(cx - dx, cy - dy), (cx + dx, cy + dy)]
tid = 4000 + int(time.time()) % 1000
def place(points, first=False):
    for slot, (x, y) in enumerate(points):
        ev(EV_ABS, ABS_MT_SLOT, slot)
        if first:
            ev(EV_ABS, ABS_MT_TRACKING_ID, tid + slot)
            ev(EV_ABS, ABS_MT_TOUCH_MAJOR, 8)
        ev(EV_ABS, ABS_MT_POSITION_X, int(x)); ev(EV_ABS, ABS_MT_POSITION_Y, int(y))
    if first: ev(EV_KEY, BTN_TOUCH, 1)
    syn()
place(pts(d0), True)
steps = max(2, int(ms / 16))
for i in range(1, steps + 1):
    time.sleep(ms / 1000 / steps)
    place(pts(d0 + (d1 - d0) * i / steps))
time.sleep(0.05)
for slot in (0, 1):
    ev(EV_ABS, ABS_MT_SLOT, slot); ev(EV_ABS, ABS_MT_TRACKING_ID, -1)
ev(EV_KEY, BTN_TOUCH, 0); syn()
os.close(fd)
