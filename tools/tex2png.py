#!/usr/bin/env python3
"""Reference decoder for School Tycoon textures: loose .tex files and the textures inside .mob containers.
Decodes mip 0 to PNG. Layout and formats: docs/formats.md.
usage: tex2png.py in.tex out.png
       tex2png.py in.mob outdir/      (writes <index>_<source name>.png per entry)
       tex2png.py --manifest <root>   (one JSON line per texture under root: test oracle for the importer)"""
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


SIG, MARK = b"\x07\x10\x00\x00\x00\x00", b"\x01\x00\x00\x30"
F_DXT3, F_PALETTE = 0x1000, 0x2000
u32 = lambda b, o: struct.unpack_from("<I", b, o)[0]


def texture(b):
    """Decode one texture blob -> (source_name, width, height, rgba bytes)."""
    name, w, h, fmt, payload, palette = texture_payload(b)
    if fmt == "PAL8":
        return name, w, h, bytes(c for i in payload for c in (palette[4*i+2], palette[4*i+1], palette[4*i], palette[4*i+3]))
    if fmt == "DXT3":
        return name, w, h, dxt3(payload, w, h)
    return name, w, h, bytes(c for i in range(0, len(payload), 4) for c in (payload[i+2], payload[i+1], payload[i], payload[i+3]))


def texture_payload(b):
    """Decode one texture blob's mip 0 -> (source_name, width, height, format, payload, palette).
    format is BGRA8 (payload = BGRA pixels), DXT3 (payload = BC2 blocks) or PAL8 (payload = indices
    into palette, BGRA entries)."""
    assert b[:6] == SIG, "not a texture"
    # Animated textures (clouds, waves) insert extra data before the header tail, shifting it by t.
    # shortcut: the tail is found by its marker and validated by the layout check; decode the inserted
    # animation data when M3 needs it.
    for m in (i for i in range(0x72, len(b)) if b.startswith(MARK, i)):
        t = m - 0x72
        w, h, bpp, flags, levels, size0 = (u32(b, t + o) for o in (0x76, 0x7A, 0x7E, 0x92, 0x9E, 0xA2))
        if not (0 < w <= 4096 and 0 < h <= 4096 and 0 < levels <= 16):
            continue
        ends_at = t + 0xAA
        palette = b""
        if flags & F_PALETTE:
            n = u32(b, ends_at)
            palette = b[ends_at + 4:ends_at + 4 + 4 * n]
            ends_at += 4 + 4 * n
        ends = struct.unpack_from(f"<{levels}I", b, ends_at)
        base = ends_at + 4 * levels
        if base == len(b) - ends[-1]:
            break
    else:
        raise AssertionError("unexpected header layout")
    px = lzo1x(b[base:base + ends[0]], size0)
    if flags & F_PALETTE:
        assert bpp == 1 and size0 == w * h
        fmt = "PAL8"
    elif flags & F_DXT3:
        assert bpp == 1 and size0 == w * h and w % 4 == 0 and h % 4 == 0
        fmt = "DXT3"
    else:
        assert bpp == 4 and size0 == w * h * 4
        fmt = "BGRA8"
    return b[6:b.index(b"\0", 6)].decode("cp1252"), w, h, fmt, px, palette


def dxt3(data, w, h):
    """DXT3/BC2 -> RGBA (for previews; the game keeps DXT3 on the GPU)."""
    out = bytearray(w * h * 4)
    rgb = lambda c: ((c >> 11 & 31) * 255 // 31, (c >> 5 & 63) * 255 // 63, (c & 31) * 255 // 31)
    blk = 0
    for by in range(0, h, 4):
        for bx in range(0, w, 4):
            alpha = int.from_bytes(data[blk:blk + 8], "little")
            c0, c1, idx = struct.unpack_from("<HHI", data, blk + 8)
            p0, p1 = rgb(c0), rgb(c1)
            pal = (p0, p1, tuple((2*a + b) // 3 for a, b in zip(p0, p1)), tuple((a + 2*b) // 3 for a, b in zip(p0, p1)))
            for i in range(16):
                o = ((by + i // 4) * w + bx + i % 4) * 4
                out[o:o + 3] = bytes(pal[idx >> (2 * i) & 3])
                out[o + 3] = (alpha >> (4 * i) & 15) * 17
            blk += 16
    return bytes(out)


def mob_entries(d):
    """Split a .mob texture container -> [(entry name, blob)]. 76-byte entries; see docs/formats.md."""
    assert u32(d, 0) == 1, "unknown .mob version"
    count, pos, out = u32(d, 4), 8 + 76 * u32(d, 4), []
    for i in range(count):
        e = 8 + 76 * i
        idx, off, size = struct.unpack_from("<3I", d, e + 64)
        assert idx == i and off == pos, "entries not contiguous"
        out.append((d[e:d.index(b"\0", e)].decode("cp1252"), d[off:off + size]))
        pos = off + size
    assert pos == len(d), "trailing bytes"
    return out


def write_png(path, w, h, rgba):
    rows = b"".join(b"\0" + rgba[y * w * 4:(y + 1) * w * 4] for y in range(h))
    chunk = lambda t, b: struct.pack(">I", len(b)) + t + b + struct.pack(">I", zlib.crc32(t + b))
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


if __name__ == "__main__":
    import os
    if sys.argv[1] == "--manifest":
        import hashlib, json
        md5 = lambda x: hashlib.md5(x).hexdigest()
        for dirpath, _, names in sorted(os.walk(sys.argv[2])):
            for n in sorted(names):
                path = os.path.join(dirpath, n)
                if not n.lower().endswith((".tex", ".mob")):
                    continue
                d = open(path, "rb").read()
                blobs = mob_entries(d) if n.lower().endswith(".mob") else [("", d)]
                for i, (_, blob) in enumerate(blobs):
                    name, w, h, fmt, payload, palette = texture_payload(blob)
                    row = {"file": os.path.relpath(path, sys.argv[2]), "index": i, "name": name,
                           "width": w, "height": h, "format": fmt, "payload_md5": md5(payload)}
                    if fmt != "DXT3":  # RGBA conversion is exact for these; DXT3 stays compressed in Godot
                        row["rgba_md5"] = md5(texture(blob)[3])
                    print(json.dumps(row))
        sys.exit(0)
    src, dst = sys.argv[1], sys.argv[2]
    d = open(src, "rb").read()
    if src.lower().endswith(".mob"):
        os.makedirs(dst, exist_ok=True)
        for i, (_, blob) in enumerate(mob_entries(d)):
            name, w, h, rgba = texture(blob)
            write_png(os.path.join(dst, f"{i}_{name.rsplit('.', 1)[0]}.png"), w, h, rgba)
        print(src.rsplit("/", 1)[-1], len(mob_entries(d)), "textures ok")
    else:
        name, w, h, rgba = texture(d)
        write_png(dst, w, h, rgba)
        print(src.rsplit("/", 1)[-1], w, h, "ok")
