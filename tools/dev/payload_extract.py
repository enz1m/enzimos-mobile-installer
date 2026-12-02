#!/usr/bin/env python3
"""Extract partition images from an Android OTA: a payload.bin (a *full* OTA: REPLACE / REPLACE_XZ /
REPLACE_BZ / ZERO / DISCARD operations only; no protobuf library needed, the manifest's few fields
are read straight from the wire format), or a block-based zip (<partition>.new.dat.br +
<partition>.transfer.list, as LineageOS's device zips are; needs Python's brotli).

  payload_extract.py <lineage-….zip | payload.bin> <out dir> [partition …]   (default: all)

Used to build a DSU image (system + system_ext + product) from a LineageOS device build
(tools/dev/make_dsu.sh).
"""
import bz2
import lzma
import os
import struct
import sys
import zipfile

BLOCK = 4096


def varint(b, i):
    r = s = 0
    while True:
        c = b[i]
        i += 1
        r |= (c & 0x7F) << s
        if c < 0x80:
            return r, i
        s += 7


def fields(b):
    """(field number, wire type, value) of a protobuf message; length-delimited values as bytes"""
    i = 0
    while i < len(b):
        key, i = varint(b, i)
        f, t = key >> 3, key & 7
        if t == 0:
            v, i = varint(b, i)
        elif t == 1:
            v = b[i:i + 8]; i += 8
        elif t == 2:
            n, i = varint(b, i)
            v = b[i:i + n]; i += n
        elif t == 5:
            v = b[i:i + 4]; i += 4
        else:
            raise ValueError(f"wire type {t}")
        yield f, t, v


def extents(b):
    start = num = 0
    for f, _, v in fields(b):
        if f == 1:
            start = v
        elif f == 2:
            num = v
    return start, num


def block_based(z, out, want):
    """<p>.new.dat.br + <p>.transfer.list (sdat2img): the data is the "new" ranges, in order"""
    import brotli
    names = [n[:-len(".transfer.list")] for n in z.namelist() if n.endswith(".transfer.list")]
    os.makedirs(out, exist_ok=True)
    for name in names:
        if want and name not in want:
            continue
        lines = z.read(name + ".transfer.list").decode().splitlines()
        cmds = lines[4:] if int(lines[0]) >= 2 else lines[2:]
        new, end = [], 0
        for c in cmds:
            op, _, rng = c.partition(" ")
            nums = [int(x) for x in rng.split(",")[1:]] if rng else []
            pairs = list(zip(nums[0::2], nums[1::2]))
            if pairs:
                end = max(end, max(b for _, b in pairs))
            if op == "new":
                new += pairs
        path = os.path.join(out, name + ".img")
        dec = brotli.Decompressor()
        buf = bytearray()
        with z.open(name + ".new.dat.br") as src, open(path + ".part", "wb") as o:
            o.truncate(end * BLOCK)
            for a, b in new:
                need = (b - a) * BLOCK
                while len(buf) < need:
                    chunk = src.read(1 << 20)
                    if not chunk:
                        sys.exit(f"{name}: data ended early")
                    buf += dec.process(chunk)
                o.seek(a * BLOCK)
                o.write(buf[:need])
                del buf[:need]
        os.replace(path + ".part", path)
        print(f"{name}.img {os.path.getsize(path) // (1024 * 1024)} MB")


def main():
    src, out = sys.argv[1], sys.argv[2]
    want = set(sys.argv[3:])
    if src.endswith(".zip"):
        z = zipfile.ZipFile(src)
        if "payload.bin" not in z.namelist():
            return block_based(z, out, want)
        info = z.getinfo("payload.bin")
        assert info.compress_type == zipfile.ZIP_STORED, "payload.bin is compressed in the zip"
        f = open(src, "rb")
        f.seek(info.header_offset)
        h = f.read(30)
        base = info.header_offset + 30 + struct.unpack("<H", h[26:28])[0] + struct.unpack("<H", h[28:30])[0]
    else:
        f = open(src, "rb")
        base = 0
    f.seek(base)
    hdr = f.read(24)
    assert hdr[:4] == b"CrAU", "not a payload"
    version, mlen = struct.unpack(">QQ", hdr[4:20])
    msig = struct.unpack(">I", hdr[20:24])[0] if version >= 2 else 0
    manifest = f.read(mlen)
    data_off = base + 24 + mlen + msig
    block = BLOCK
    parts = []
    for fn, _, v in fields(manifest):
        if fn == 3:
            block = v
        elif fn == 13:  # PartitionUpdate
            name, ops, size = None, [], None
            for pf, _, pv in fields(v):
                if pf == 1:
                    name = pv.decode()
                elif pf == 7:  # new_partition_info
                    for qf, _, qv in fields(pv):
                        if qf == 1:
                            size = qv
                elif pf == 8:
                    ops.append(pv)
            parts.append((name, size, ops))
    os.makedirs(out, exist_ok=True)
    for name, size, ops in parts:
        if want and name not in want:
            continue
        path = os.path.join(out, name + ".img")
        with open(path + ".part", "wb") as o:
            if size:
                o.truncate(size)
            for op in ops:
                typ = 0; doff = dlen = 0; dst = []
                for of, _, ov in fields(op):
                    if of == 1:
                        typ = ov
                    elif of == 2:
                        doff = ov
                    elif of == 3:
                        dlen = ov
                    elif of == 6:
                        dst.append(extents(ov))
                if typ in (6, 7):  # ZERO, DISCARD: already zero (sparse)
                    continue
                f.seek(data_off + doff)
                blob = f.read(dlen)
                if typ == 0:
                    data = blob
                elif typ == 1:
                    data = bz2.decompress(blob)
                elif typ == 8:
                    data = lzma.decompress(blob)
                else:
                    sys.exit(f"{name}: operation type {typ} (not a full OTA?)")
                pos = 0
                for start, num in dst:
                    o.seek(start * block)
                    o.write(data[pos:pos + num * block])
                    pos += num * block
        os.replace(path + ".part", path)
        print(f"{name}.img {os.path.getsize(path) // (1024 * 1024)} MB")


if __name__ == "__main__":
    main()
