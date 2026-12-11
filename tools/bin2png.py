#!/usr/bin/env python3
"""Reference decoder for the UI image containers (Data/UI/**/*.bin). Layout: docs/formats.md.
usage: bin2png.py in.bin outdir/       (one PNG per image, named <index>_<image name>.png)
       bin2png.py --check <root>        (decode every UI .bin under root; list unsupported images)
       bin2png.py --manifest <root>     (one JSON line per image: the importer's oracle)"""
import os, struct, sys


class Unsupported(Exception):
    """A known image variant this decoder does not handle (reported, not an error)."""


def u32(d, o):
    return struct.unpack_from("<I", d, o)[0]


def entries(d):
    """-> (container name, [(image name, image blob)]). See widgets() for the widget records."""
    assert u32(d, 0) in (0, 100), f"unknown .bin version {u32(d, 0)}"
    nimg, nrec = u32(d, 0x50), u32(d, 0x54)
    table = 0x58 + 4 * nrec  # the widget record offsets come first, then the image offsets
    out = []
    for i in range(nimg):  # entries may share an offset; each image's own size field gives its extent
        o = u32(d, table + 4 * i)
        assert table + 4 * nimg <= o and o + 70 <= len(d), "image table"
        size = u32(d, o + 66)
        assert o + 64 + size <= len(d), "image past end of file"
        out.append((d[o:d.index(b"\0", o)].decode("cp1252"), d[o + 64:o + 64 + size]))
    return d[0xC:d.index(b"\0", 0xC)].decode("cp1252"), out


def widgets(d):
    """-> [{"name", "frames": [{"rect": [x0, y0, x1, y1], "ms", "layers": [{"src": [x0, y0, x1, y1],
    "dst": [x, y], "image": index}]}]}]. A record is a 64-byte name, u32 frame count and that many frame
    offsets; a frame is 28 + 4*L bytes (i32 inclusive rect x0, y0, x1, y1, f32 ms, u32 layer count L,
    u32 0, then L * u32 layer offsets); a layer is 28 bytes (i32 inclusive source rect x0, y0, x1, y1,
    i32 destination x, y, u32 file offset of its image entry)."""
    nimg, nrec = u32(d, 0x50), u32(d, 0x54)
    image_at = {}
    for i in range(nimg):
        image_at.setdefault(u32(d, 0x58 + 4 * (nrec + i)), i)  # shared offsets resolve to the first entry
    out = []
    for k in range(nrec):
        o = u32(d, 0x58 + 4 * k)
        frames = []
        for j in range(u32(d, o + 64)):
            f = u32(d, o + 68 + 4 * j)
            *rect, ms, nlayers, zero = struct.unpack_from("<4if2I", d, f)
            assert zero == 0, "frame record"
            layers = []
            for L in range(nlayers):
                lo = u32(d, f + 28 + 4 * L)
                *src, dx, dy, img = struct.unpack_from("<6iI", d, lo)
                assert img in image_at, "layer image offset"
                layers.append({"src": src, "dst": [dx, dy], "image": image_at[img]})
            frames.append({"rect": rect, "ms": ms, "layers": layers})
        out.append({"name": d[o:d.index(b"\0", o)].decode("cp1252"), "frames": frames})
    return out


def image(b):
    """Image blob -> (width, height, RGBA bytes)."""
    assert b[:2] == b"CD", "image magic"
    size, w, h = struct.unpack_from("<IHH", b, 2)
    rle, npal = b[10], b[11]
    assert size == len(b) and rle in (0, 1), "image header"
    pal = []
    for (c,) in struct.iter_unpack("<H", b[33:33 + 2 * npal]):  # RGB555
        pal.append(bytes(((c >> 10 & 31) * 255 // 31, (c >> 5 & 31) * 255 // 31, (c & 31) * 255 // 31)))
    data = 33 + 2 * npal
    out = bytearray(4 * w * h)
    if rle == 0:
        assert size == data + w * h, "unpacked image size"
        for i, p in enumerate(b[data:size]):
            out[4 * i:4 * i + 4] = pal[p] + b"\xff"
        return w, h, bytes(out)
    rows = struct.unpack_from(f"<{h}I", b, data)
    if rows[0] != data + 4 * h:
        raise Unsupported("compressed animation frame")
    for y in range(h):
        q, e, x = rows[y], rows[y + 1] if y + 1 < h else size, y * w
        while True:
            assert q < e, f"row {y} has no terminator"
            op = b[q]
            q += 1
            if op == 0:  # end of row; the rest stays transparent
                break
            if op == 1:  # skip n transparent pixels
                x += struct.unpack_from("<H", b, q)[0]
                q += 2
            elif op == 2:  # n pixels of (palette index, 5-bit alpha)
                n = struct.unpack_from("<H", b, q)[0]
                for i in range(n):
                    p, a = b[q + 2 + 2 * i], b[q + 3 + 2 * i]
                    out[4 * x:4 * x + 4] = pal[p] + bytes((a * 255 // 31,))
                    x += 1
                q += 2 + 2 * n
            elif op == 4:  # n black pixels, one alpha 0-31 each (drop shadows)
                n = struct.unpack_from("<H", b, q)[0]
                for a in b[q + 2:q + 2 + n]:
                    out[4 * x:4 * x + 4] = bytes((0, 0, 0, a * 255 // 31))
                    x += 1
                q += 2 + n
            elif op == 5:  # n black pixels sharing one alpha
                n, a = struct.unpack_from("<HB", b, q)
                out[4 * x:4 * x + 4 * n] = bytes((0, 0, 0, a * 255 // 31)) * n
                x += n
                q += 3
            elif op >= 0xC0:  # n literal indices
                for p in b[q:q + op - 0xC0]:
                    out[4 * x:4 * x + 4] = pal[p] + b"\xff"
                    x += 1
                q += op - 0xC0
            elif op >= 0x80:  # run of n copies of one index
                out[4 * x:4 * x + 4 * (op - 0x80)] = (pal[b[q]] + b"\xff") * (op - 0x80)
                x += op - 0x80
                q += 1
            else:
                raise Unsupported(f"row opcode {op:#x}")
            assert x <= (y + 1) * w, f"row {y} overflows"
        assert q == e, f"row {y} length"
    return w, h, bytes(out)


def ui_bins(root):
    for dirpath, _, names in sorted(os.walk(root)):
        for n in sorted(names):
            p = os.path.join(dirpath, n)
            if n.lower().endswith(".bin") and "/ui/" in p.replace("\\", "/").lower():
                yield p


if __name__ == "__main__":
    if sys.argv[1] == "--widgets":  # one JSON line per file, for the importer's tests
        import json
        for p in ui_bins(sys.argv[2]):
            print(json.dumps({"file": os.path.relpath(p, sys.argv[2]), "widgets": widgets(open(p, "rb").read())}))
        sys.exit(0)
    if sys.argv[1] in ("--check", "--manifest"):
        import hashlib, json
        ok, skipped = 0, []
        for p in ui_bins(sys.argv[2]):
            rel = os.path.relpath(p, sys.argv[2])
            widgets(open(p, "rb").read())  # strict checks
            for i, (name, blob) in enumerate(entries(open(p, "rb").read())[1]):
                try:
                    w, h, rgba = image(blob)
                except Unsupported as e:
                    skipped.append((rel, i, name, str(e)))
                    row = {"file": rel, "index": i, "name": name, "unsupported": str(e)}
                else:
                    ok += 1
                    row = {"file": rel, "index": i, "name": name, "width": w, "height": h,
                           "rgba_md5": hashlib.md5(rgba).hexdigest()}
                if sys.argv[1] == "--manifest":
                    print(json.dumps(row))
        if sys.argv[1] == "--check":
            kinds = {}
            for rel, _, _, why in skipped:
                kinds[(rel, why)] = kinds.get((rel, why), 0) + 1
            for (rel, why), n in sorted(kinds.items()):
                print(f"SKIP {rel}: {n} x {why}")
            print(f"{ok} images ok, {len(skipped)} unsupported")
        sys.exit(0)
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # sibling module, also under python -I
    from tex2png import write_png
    os.makedirs(sys.argv[2], exist_ok=True)
    name, imgs = entries(open(sys.argv[1], "rb").read())
    for i, (iname, blob) in enumerate(imgs):
        try:
            w, h, rgba = image(blob)
        except Unsupported as e:
            print("skip", iname, e)
            continue
        write_png(os.path.join(sys.argv[2], f"{i}_{iname}.png"), w, h, rgba)
    print(name, len(imgs), "images")
