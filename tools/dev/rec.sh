#!/bin/bash
# rec.sh NAME SECONDS "input cmd; input cmd" [fps]  -> records screen while running cmds, extracts frame strip
. "$(dirname "$0")/env.sh"
name=$1; secs=$2; cmds=$3; fps=${4:-10}
A shell "screenrecord --size 540x1200 --bit-rate 8000000 --time-limit $secs /sdcard/rec_$name.mp4" &
RP=$!
sleep 0.6
A shell "$cmds"
wait $RP
A pull /sdcard/rec_$name.mp4 $SHOTS/rec_$name.mp4 >/dev/null 2>&1
# don't leave recordings in the phone's shared storage (they'd show up in its Gallery / ~/Videos)
A shell rm -f /sdcard/rec_$name.mp4
rm -rf $SHOTS/rec_$name; mkdir -p $SHOTS/rec_$name
ffmpeg -loglevel error -i $SHOTS/rec_$name.mp4 -vf "fps=$fps,scale=216:-1" $SHOTS/rec_$name/f_%03d.png
python3 - $SHOTS/rec_$name <<'PY'
import sys,glob
from PIL import Image
fs=sorted(glob.glob(sys.argv[1]+"/f_*.png"))
ims=[Image.open(f).convert("RGB") for f in fs]
if not ims: sys.exit()
cols=min(len(ims),8); rows=(len(ims)+cols-1)//cols
w,h=ims[0].size
out=Image.new("RGB",(cols*(w+3),rows*(h+3)),(255,0,255))
for i,im in enumerate(ims): out.paste(im,((i%cols)*(w+3),(i//cols)*(h+3)))
out.save(sys.argv[1]+"_grid.png"); print(sys.argv[1]+"_grid.png", len(ims),"frames")
PY
