#!/bin/bash
# shot.sh NAME  -> full + half-size PNG in build/shots
. "$(dirname "$0")/env.sh"
mkdir -p $SHOTS
A exec-out screencap -p > $SHOTS/$1.png
python3 -c "from PIL import Image; im=Image.open('$SHOTS/$1.png'); im.resize((im.width//3,im.height//3)).save('$SHOTS/$1_s.png')"
echo $SHOTS/$1_s.png
