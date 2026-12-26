#!/usr/bin/env python3
"""Do our packages still load on today's Arch Linux ARM?

Arch replaces a library's soname (libfoo.so.3 -> libfoo.so.4) whenever upstream does, and a program or
driver of ours linked to the old one stops loading: on a phone after its next system update, on a new
install at once. This reads what every binary in our packages links, and looks for each library in our
packages and in Arch Linux ARM's current file lists.

  tools/release/check_libs.py                    the published release
  tools/release/check_libs.py build/packages     packages about to be published

Exit status: 0 all found, 1 something is missing, 2 the check couldn't run.
Needs bsdtar and readelf.
"""
import os
import re
import subprocess
import sys
import tempfile
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

OURS = "https://mobile-packages.enzim.dev/enzimos-mobile/aarch64"
ARCH = os.environ.get("ENZ_ALARM_MIRROR", "http://mirror.archlinuxarm.org/aarch64")
SONAME = re.compile(r"\.so(\.|$)")


def fetch(url, to):
    request = urllib.request.Request(url, headers={"User-Agent": "check-libs"})
    with urllib.request.urlopen(request, timeout=60) as reply, open(to, "wb") as out:
        while chunk := reply.read(1 << 20):
            out.write(chunk)
    return to


def run(*command):
    return subprocess.run(command, check=True, capture_output=True, text=True, errors="replace").stdout


def arch_libraries(work):
    """The file name of every library in Arch Linux ARM's repositories"""
    names = set()

    def one(repo):
        listing = run("bsdtar", "-xOf", fetch(f"{ARCH}/{repo}/{repo}.files", work / f"{repo}.files"), "*/files")
        return {line.rsplit("/", 1)[-1] for line in listing.splitlines() if SONAME.search(line)}

    with ThreadPoolExecutor(3) as pool:
        for found in pool.map(one, ["core", "extra", "alarm"]):
            names |= found
    if "libc.so.6" not in names:
        raise RuntimeError("Arch Linux ARM's file lists look incomplete")
    return names


def published(work):
    database = fetch(f"{OURS}/enzimos-mobile.db", work / "ours.db")
    files = re.findall(r"%FILENAME%\n(\S+)", run("bsdtar", "-xOf", database, "*/desc"))
    (work / "packages").mkdir()
    with ThreadPoolExecutor(4) as pool:
        return list(pool.map(lambda f: fetch(f"{OURS}/{f}", work / "packages" / f), files))


def links(package, work):
    """What a package's binaries need, and the libraries it brings"""
    root = work / "root" / package.name
    root.mkdir(parents=True)
    # (setuid and unreadable modes don't matter here)
    subprocess.run(["bsdtar", "-xf", package, "-C", root, "--no-same-permissions"], check=True)
    needs, brings = [], set()
    for path in root.rglob("*"):
        if SONAME.search(path.name):
            brings.add(path.name)
        if path.is_symlink() or not path.is_file():
            continue
        with open(path, "rb") as f:
            # (ELF, 64-bit; Android's own programs, linked to its libraries, aren't Arch's business)
            if f.read(5) != b"\x7fELF\x02":
                continue
        dynamic = run("readelf", "-Wdl", path)
        if "/system/bin/linker64" in dynamic:
            continue
        linked = re.findall(r"\(NEEDED\).*\[(.+?)\]", dynamic)
        # (Android's libc has no version in its name)
        if "libc.so" not in linked:
            needs += [(str(path.relative_to(root)), lib) for lib in linked]
    return needs, brings


def main():
    with tempfile.TemporaryDirectory(prefix="check-libs-", dir=os.environ.get("ENZ_TMP")) as tmp:
        work = Path(tmp)
        packages = sorted(Path(sys.argv[1]).glob("*.pkg.tar.zst")) if len(sys.argv) > 1 else published(work)
        if not packages:
            raise RuntimeError("no packages to check")
        available = arch_libraries(work)
        found = {p.name: links(p, work) for p in packages}
        for _, brings in found.values():
            available |= brings
        missing = [(name, path, lib) for name, (needs, _) in found.items() for path, lib in needs if lib not in available]
    for name, path, lib in missing:
        print(f"{name}: {path} needs {lib}, which Arch Linux ARM no longer has")
    print(f"{len(packages)} packages checked, {len(missing)} missing libraries")
    return 1 if missing else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as error:  # noqa: BLE001 (a failed check is never a passed one)
        print(f"error: {error}", file=sys.stderr)
        sys.exit(2)
