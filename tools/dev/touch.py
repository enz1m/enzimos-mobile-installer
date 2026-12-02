#!/usr/bin/env python3
"""Replay a one-finger path on the phone's touchscreen at a real finger's rate (~120 Hz), unlike
`input motionevent` (one process per event, ~40 ms apart). Runs in the chroot (tools/dev/touch.sh).

Steps (physical px, ms), separated by ';':
  down X Y          finger down
  hold MS           stay still
  move X Y MS       glide there in MS (eased)
  up                lift
"""
import struct, sys, time

DEV = "/dev/input/event5"  # NVTCapacitiveTouchScreen on the dev phone (getevent -pl)
EV_SYN, EV_KEY, EV_ABS = 0, 1, 3
SYN_REPORT, BTN_TOUCH, BTN_TOOL_FINGER = 0, 0x14A, 0x145
ABS_MT_SLOT, ABS_MT_POSITION_X, ABS_MT_POSITION_Y, ABS_MT_TRACKING_ID = 0x2F, 0x35, 0x36, 0x39
STEP = 1 / 120


def main(script):
    f = open(DEV, "wb", buffering=0)

    def emit(*evs):
        now = time.time()
        sec, usec = int(now), int((now % 1) * 1e6)
        f.write(b"".join(struct.pack("llHHi", sec, usec, t, c, v) for t, c, v in evs + ((EV_SYN, SYN_REPORT, 0),)))

    x = y = 0.0
    down = False
    try:
        for step in filter(None, (s.strip() for s in script.split(";"))):
            p = step.split()
            if p[0] == "down":
                x, y = float(p[1]), float(p[2])
                emit((EV_ABS, ABS_MT_SLOT, 0), (EV_ABS, ABS_MT_TRACKING_ID, 4242),
                     (EV_ABS, ABS_MT_POSITION_X, int(x)), (EV_ABS, ABS_MT_POSITION_Y, int(y)),
                     (EV_KEY, BTN_TOUCH, 1), (EV_KEY, BTN_TOOL_FINGER, 1))
                down = True
            elif p[0] == "hold":
                time.sleep(float(p[1]) / 1000)
            elif p[0] == "move":
                tx, ty, ms = float(p[1]), float(p[2]), float(p[3])
                n = max(1, int(ms / 1000 / STEP))
                x0, y0 = x, y
                t0 = time.monotonic()
                for i in range(1, n + 1):
                    k = i / n
                    e = k * k * (3 - 2 * k)
                    x, y = x0 + (tx - x0) * e, y0 + (ty - y0) * e
                    emit((EV_ABS, ABS_MT_POSITION_X, int(x)), (EV_ABS, ABS_MT_POSITION_Y, int(y)))
                    time.sleep(max(0.0, t0 + i * STEP - time.monotonic()))
            elif p[0] == "up":
                emit((EV_ABS, ABS_MT_TRACKING_ID, -1), (EV_KEY, BTN_TOUCH, 0), (EV_KEY, BTN_TOOL_FINGER, 0))
                down = False
    finally:
        if down:  # never leave a finger on the screen
            emit((EV_ABS, ABS_MT_TRACKING_ID, -1), (EV_KEY, BTN_TOUCH, 0), (EV_KEY, BTN_TOOL_FINGER, 0))
        f.close()


if __name__ == "__main__":
    main(" ".join(sys.argv[1:]))
