#!/usr/bin/env python3
"""The libraries an app needs that its Flatpak runtime doesn't have, copied from the Linux system's
sysroot into the app (/app/lib), with the ones they need in turn.

  bundle_libs.py <runtime files dir> <sysroot> <app files dir> <ELF>…

Each ELF's NEEDED entries are looked up in the runtime first; a library it lacks comes from the
sysroot (the Arch build the app was linked against). A copied library needing a newer glibc than the
runtime's is an error: it wouldn't load there.
"""
import os
import re
import shutil
import subprocess
import sys

runtime, sysroot, files, *elves = sys.argv[1:]
RUNTIME_DIRS = [os.path.join(runtime, d) for d in ("lib/aarch64-linux-gnu", "lib", "lib/aarch64-linux-gnu/GL/default/lib")]
SYS_DIRS = [os.path.join(sysroot, d) for d in ("usr/lib", "lib")]
OUT = os.path.join(files, "lib")


def needed(path):
    out = subprocess.run(["readelf", "-dW", path], capture_output=True, text=True).stdout
    return re.findall(r"\(NEEDED\)\s+Shared library: \[(.+?)\]", out)


def glibc_needs(path):
    out = subprocess.run(["readelf", "-VW", path], capture_output=True, text=True).stdout
    versions = re.findall(r"Name: GLIBC_(\d+)\.(\d+)", out)
    return max(((int(a), int(b)) for a, b in versions), default=(0, 0))


def runtime_glibc():
    libc = os.path.join(runtime, "lib/aarch64-linux-gnu/libc.so.6")
    data = open(libc, "rb").read()
    m = re.search(rb"release version (\d+)\.(\d+)", data)
    return (int(m[1]), int(m[2]))


def find(name, dirs):
    for d in dirs:
        p = os.path.join(d, name)
        if os.path.exists(p):
            return p
    return None


limit = runtime_glibc()
copied, queue, failures = set(), list(elves), []
while queue:
    elf = queue.pop()
    for name in needed(elf):
        if name in copied or find(name, RUNTIME_DIRS) or (os.path.isdir(OUT) and os.path.exists(os.path.join(OUT, name))):
            continue
        src = find(name, SYS_DIRS)
        if src is None:
            failures.append(f"{name} (needed by {os.path.basename(elf)}) is in neither the runtime nor the sysroot")
            continue
        real = os.path.realpath(src)
        os.makedirs(OUT, exist_ok=True)
        dest = os.path.join(OUT, name)
        shutil.copy2(real, dest)
        os.chmod(dest, 0o755)
        copied.add(name)
        need = glibc_needs(dest)
        if need > limit:
            failures.append(f"{name} needs glibc {need[0]}.{need[1]}, the runtime has {limit[0]}.{limit[1]}")
        queue.append(dest)
for name in sorted(copied):
    print(name)
if failures:
    sys.stderr.write("\n".join(failures) + "\n")
    sys.exit(1)
