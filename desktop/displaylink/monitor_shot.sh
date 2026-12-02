#!/bin/bash
# monitor_shot.sh NAME [scale]: what desktop mode sends to the dock's monitor (the shared frame
# buffer, read on the phone and downscaled there: the USB link is slow while the dock streams)
# → build/shots/NAME.png
set -euo pipefail
cd "$(dirname "$0")/../.."
. tools/dev/env.sh
NAME=${1:?name}; K=${2:-2}
cat > "$SCRATCH/monitor_shot.py" <<'PY'
import struct, sys
k = int(sys.argv[1])
with open('/androidcache/desktop-fb', 'rb') as f:
    w, h, serial, flags = struct.unpack('<4I', f.read(16)); f.seek(32)
    d = f.read(w * h * 4)
out = bytearray()
for y in range(0, h, k):
    row = memoryview(d)[y * w * 4:(y + 1) * w * 4]
    for x in range(0, w, k):
        out += row[x * 4:x * 4 + 3]
rows = len(range(0, h, k))
if flags & 1:
    rw = len(range(0, w, k)) * 3
    out = b''.join(out[i * rw:(i + 1) * rw] for i in reversed(range(rows)))
open('/tmp/monitor_shot.rgb', 'wb').write(struct.pack('<2I', len(range(0, w, k)), rows) + bytes(out))
PY
A push "$SCRATCH/monitor_shot.py" /data/local/tmp/monitor_shot.py >/dev/null
SU "cp /data/local/tmp/monitor_shot.py /data/local/tmp/chrootarch/tmp/ && /system/bin/chroot /data/local/tmp/chrootarch /usr/bin/python3 /tmp/monitor_shot.py $K && cp /data/local/tmp/chrootarch/tmp/monitor_shot.rgb /data/local/tmp/ && chmod 644 /data/local/tmp/monitor_shot.rgb && rm -f /data/local/tmp/chrootarch/tmp/monitor_shot.* /data/local/tmp/monitor_shot.py"
mkdir -p "$SHOTS"
A pull /data/local/tmp/monitor_shot.rgb "$SCRATCH/monitor_shot.rgb" >/dev/null
SU "rm -f /data/local/tmp/monitor_shot.rgb"
python3 -I - "$SCRATCH/monitor_shot.rgb" "$SHOTS/$NAME.png" <<'PY'
import struct, sys
from PIL import Image
d = open(sys.argv[1], 'rb').read(); w, h = struct.unpack('<2I', d[:8])
Image.frombytes('RGB', (w, h), d[8:8 + w * h * 3]).save(sys.argv[2])
PY
echo "$SHOTS/$NAME.png"
