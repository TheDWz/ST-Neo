#!/usr/bin/env python3
"""Minimal InstallShield v6+ cabinet extractor (data1.hdr + dataN.cab).
Layout follows unshield's documentation of the format. Verifies MD5 of every file.
usage: isextract.py <dir with data1.hdr> <outdir> [--list]
"""
import hashlib, os, struct, sys, zlib

SPLIT, OBFUSCATED, COMPRESSED, INVALID = 1, 2, 4, 8
LINK_PREV = 1

src, out = sys.argv[1], sys.argv[2]
listing = "--list" in sys.argv
h = open(os.path.join(src, "data1.hdr"), "rb").read()
u16 = lambda b, o: struct.unpack_from("<H", b, o)[0]
u32 = lambda b, o: struct.unpack_from("<I", b, o)[0]
u64 = lambda b, o: struct.unpack_from("<Q", b, o)[0]
cstr = lambda b, o: b[o:b.index(b"\0", o)].decode("cp1252")

cdo = u32(h, 12)
ft_off, dir_count, file_count, ft_off2 = u32(h, cdo + 0x0C), u32(h, cdo + 0x1C), u32(h, cdo + 0x28), u32(h, cdo + 0x2C)
ft = cdo + ft_off
dirs = [cstr(h, ft + u32(h, ft + 4 * i)) for i in range(dir_count)]

vols = {}
def vol(n):
    if n not in vols:
        vols[n] = open(os.path.join(src, f"data{n}.cab"), "rb")
    return vols[n]

def descriptor(i):
    p = ft + ft_off2 + i * 0x57
    return dict(flags=u16(h, p), size=u64(h, p + 2), csize=u64(h, p + 10), offset=u64(h, p + 18),
                md5=h[p + 26:p + 42], name=u32(h, p + 58), dir=u16(h, p + 62),
                link_prev=u32(h, p + 76), link_flags=h[p + 84], volume=u16(h, p + 85))

def read_compressed(d):
    # shortcut: assumes files are not split across volumes (checked by assert); handle SPLIT if a disc needs it
    assert not d["flags"] & SPLIT, "split file not supported"
    f = vol(d["volume"]); f.seek(d["offset"])
    return f.read(d["csize"])

def inflate_chunks(raw):
    outb, pos = bytearray(), 0
    while pos < len(raw):
        n = u16(raw, pos); pos += 2
        outb += zlib.decompressobj(-15).decompress(raw[pos:pos + n]); pos += n
    return bytes(outb)

ok = bad = 0
for i in range(file_count):
    d = descriptor(i)
    if d["flags"] & INVALID or d["name"] == 0 or d["offset"] == 0:
        continue  # offset 0 = placeholder for a setup file kept on the disc root, not in the cab
    if d["link_flags"] & LINK_PREV:
        d = {**descriptor(d["link_prev"]), "name": d["name"], "dir": d["dir"]}
    rel = os.path.join(dirs[d["dir"]].replace("\\", "/"), cstr(h, ft + d["name"]))
    if listing:
        print(d["volume"], d["size"], rel); continue
    assert not d["flags"] & OBFUSCATED, rel
    raw = read_compressed(d)
    data = inflate_chunks(raw) if d["flags"] & COMPRESSED else raw
    good = len(data) == d["size"] and hashlib.md5(data).digest() == d["md5"]
    ok, bad = ok + good, bad + (not good)
    if not good:
        print("MD5 MISMATCH", rel, file=sys.stderr)
    dst = os.path.join(out, rel.lstrip("/"))
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    open(dst, "wb").write(data)
if not listing:
    print(f"extracted {ok} ok, {bad} bad")
    sys.exit(1 if bad else 0)
