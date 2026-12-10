#!/usr/bin/env python3
"""Probe: decode a School Tycoon .tex (LZO1X-compressed mip 0) to PNG. usage: tex2png.py in.tex out.png"""
import struct, sys, zlib

def lzo1x(src, out_len):
    out, ip = bytearray(), 0
    def ext(base):
        nonlocal ip
        n = 0
        while src[ip] == 0:
            n += 255; ip += 1
        n += base + src[ip]; ip += 1
        return n
    def lits(n):
        nonlocal ip
        out.extend(src[ip:ip + n]); ip += n
    def match(dist, n):
        s = len(out) - dist
        assert s >= 0, "bad distance"
        for k in range(n):  # byte-wise: overlapping copies are legal
            out.append(out[s + k])
    state = 0
    if src[0] > 17:
        t = src[0] - 17; ip = 1; lits(t); state = 4 if t >= 4 else t
    while True:
        t = src[ip]; ip += 1
        if t < 16:
            if state == 0:
                n = ext(15) if t == 0 else t
                lits(n + 3); state = 4; continue
            h = src[ip]; ip += 1
            if state == 4:
                match((h << 2) + ((t >> 2) & 3) + 2049, 3)
            else:
                match((h << 2) + ((t >> 2) & 3) + 1, 2)
        elif t < 32:
            n = ext(7) if (t & 7) == 0 else t & 7
            d = struct.unpack_from("<H", src, ip)[0]; ip += 2
            dist = 16384 + ((t & 8) << 11) + (d >> 2)
            if dist == 16384:
                break
            match(dist, n + 2); t = d
        elif t < 64:
            n = ext(31) if (t & 31) == 0 else t & 31
            d = struct.unpack_from("<H", src, ip)[0]; ip += 2
            match((d >> 2) + 1, n + 2); t = d
        else:
            h = src[ip]; ip += 1
            n = 3 + ((t >> 5) & 1) if t < 128 else 5 + ((t >> 5) & 3)
            match((h << 3) + ((t >> 2) & 7) + 1, n)
        s = t & 3
        lits(s); state = s
    assert len(out) == out_len, (len(out), out_len)
    return bytes(out)

d = open(sys.argv[1], "rb").read()
w, h, levels = struct.unpack_from("<I", d, 0x76)[0], struct.unpack_from("<I", d, 0x7a)[0], struct.unpack_from("<I", d, 0x9e)[0]
ends = struct.unpack_from(f"<{levels}I", d, 0xaa)
base = len(d) - ends[-1]
assert base == 0xaa + 4 * levels, "unexpected header layout"
px = lzo1x(d[base:base + ends[0]], w * h * 4)  # BGRA
rows = b"".join(b"\0" + bytes(c for i in range(w) for c in (px[(y*w+i)*4+2], px[(y*w+i)*4+1], px[(y*w+i)*4], px[(y*w+i)*4+3])) for y in range(h))
chunk = lambda t, b: struct.pack(">I", len(b)) + t + b + struct.pack(">I", zlib.crc32(t + b))
open(sys.argv[2], "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))
print(sys.argv[1].rsplit("/", 1)[-1], w, h, levels, "ok")
