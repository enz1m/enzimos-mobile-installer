"""Bundle Photos' two command-line decoders without changing the app's library path.

The Arch codecs can require a newer libc than the Flatpak platform. Keep the
matching interpreter and their dependencies private to these two processes.
"""
import re
import shutil
import subprocess
import sys
from pathlib import Path

runtime, sysroot, files = map(Path, sys.argv[1:])
platform = runtime / "lib/aarch64-linux-gnu"
# Reuse matching platform SONAMEs for XML (including its ICU data) and AV1.
# Keep Arch libheif: the platform build lacks the HEVC decoder we need.
shared = {"libxml2.so.16", "libaom.so.3"}
lib = sysroot / "usr/lib"
dest = files / "libexec/photo-codecs"
dest.mkdir(parents=True, exist_ok=True)
queue = [files / "libexec/enzimos-guard.so"]
for tool in ("dcraw_emu", "magick"):
    program = files / f"libexec/guarded-{tool}"
    shutil.copy2(sysroot / "usr/bin" / tool, program)
    subprocess.run(["patchelf", "--set-interpreter",
                    "/app/libexec/photo-codecs/ld-linux-aarch64.so.1", program], check=True)
    queue.append(program)

# ImageMagick loads these by name. Do not copy delegates or arbitrary plugins.
coders, = lib.glob("ImageMagick-*/modules-*/coders")
for name in ("heic", "jpeg", "jxl", "png", "psd", "tga"):
    for ext in ("so", "la"):
        target = dest / f"{name}.{ext}"
        shutil.copy2(coders / target.name, target)
        if ext == "so":
            queue.append(target)
shutil.copytree(sysroot / "usr/share/licenses/imagemagick", files / "share/licenses/imagemagick",
                dirs_exist_ok=True)

seen = set()
while queue:
    dynamic = subprocess.check_output(["readelf", "-dW", queue.pop()], text=True)
    for name in re.findall(r"\(NEEDED\).*?\[(.*?)\]", dynamic):
        if name in seen:
            continue
        if Path(name).name != name:
            raise ValueError(f"unexpected dependency {name}")
        seen.add(name)
        if name in shared and (platform / name).is_file():
            continue
        shutil.copy2(lib / name, dest / name)
        queue.append(dest / name)
