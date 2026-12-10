#!/usr/bin/env python3
"""Reference parser for School Tycoon .mesh files (versions 52, 53, 55). Layout: docs/formats.md.
usage: mesh2obj.py in.mesh outdir/      (OBJ + MTL + decoded textures from the mesh's _materials.mob)
       mesh2obj.py --check <root>       (parse every .mesh under root strictly, report failures)
       mesh2obj.py --manifest <root>    (one JSON line per mesh: counts and section hashes, the importer's oracle)
       mesh2obj.py --nodes <file|root>  (one JSON line per decoded scene node)"""
import os, struct, sys

NO_MATERIAL = 0xFFFFFFFF


class Reader:
    def __init__(self, d, pos=0):
        self.d, self.pos = d, pos

    def take(self, n):
        assert n >= 0 and self.pos + n <= len(self.d), f"read past end at {self.pos:#x} (+{n})"
        self.pos += n
        return self.d[self.pos - n:self.pos]

    def u32(self):
        return struct.unpack("<I", self.take(4))[0]

    def arr(self, fmt, n):
        return list(struct.iter_unpack("<" + fmt, self.take(struct.calcsize(fmt) * n)))


def parse_all(d):
    """A .mesh file is one or more meshes back to back (the first is the scene root; later ones are
    LODs and parts, which use the first mesh's material library)."""
    meshes, pos = [], 0
    while pos < len(d):
        meshes.append(parse(d, pos))
        pos = meshes[-1]["end"]
    assert "library" in meshes[0], "first mesh has no material library"
    link_hierarchy(meshes)
    return meshes


def link_hierarchy(meshes):
    """Children follow their parent depth-first. A parent's child_refs index its own nodes: each one is
    the slot holding a child's transform (relative to the parent), paired with the children in REVERSE
    order (the last child sits in the first slot). Sets parent (-1 for the root), slot and local (the
    slot's 3x4 row-vector matrix). A file may list more children than it holds (Wind.mesh)."""
    meshes[0].update(parent=-1, slot=-1, local=IDENTITY)
    nxt = 1

    def walk(k):
        nonlocal nxt
        for ref in reversed(meshes[k]["child_refs"]):
            if nxt >= len(meshes):
                return
            c, nxt = nxt, nxt + 1
            meshes[c].update(parent=k, slot=ref, local=meshes[k]["nodes"][ref]["matrix"])
            walk(c)
    walk(0)
    assert nxt == len(meshes), f"{len(meshes) - nxt} meshes outside the hierarchy"


IDENTITY = (1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0)


def compose(a, b):
    """Row-vector 3x4 affine matrices: the result applies a, then b."""
    rot = [sum(a[i * 3 + k] * b[k * 3 + j] for k in range(3)) for i in range(3) for j in range(3)]
    return tuple(rot) + tuple(sum(a[9 + k] * b[k * 3 + j] for k in range(3)) + b[9 + j] for j in range(3))


def world_matrices(meshes):
    world = []
    for m in meshes:  # parents always come before their children
        world.append(m["local"] if m["parent"] < 0 else compose(m["local"], world[m["parent"]]))
    return world


def node_payload(node) -> dict | None:
    """Decodes known scene-node payloads (1020 xref, 50003 area, 50000 point, 62 particles/sound,
    107 sun)."""
    nid, b = node["id"], node["blob"]
    if nid == 1020:
        assert len(b) >= 16, f"1020 blob too short ({len(b)})"
        u0, u1, u2, off = struct.unpack_from("<4I", b, 0)
        assert (u0, u1, u2) == (0x10, 0, 0x10) and off <= len(b), f"1020 header {(u0, u1, u2, off)}"
        nul = b.index(b"\0", 16)
        fname = b[16:nul].decode("cp1252")
        tail_raw = b[nul + 1:]
        tail_nul = tail_raw.find(b"\0")
        tail = (tail_raw[:tail_nul] if tail_nul >= 0 else tail_raw).decode("cp1252").strip()
        assert tail.lower().startswith("attach=xrefnode"), f"1020 attach {tail!r}"
        name = tail.split(",", 1)[1].strip() if "," in tail else ""
        return {"kind": "xref", "file": fname, "name": name}
    if nid == 50003:
        assert len(b) >= 24, f"50003 blob too short ({len(b)})"
        vals = struct.unpack_from("<6f", b, 0)
        raw = b[24:]
        nul = raw.find(b"\0")
        if nul >= 0:
            raw = raw[:nul]
        nl = raw.find(b"\n")
        if nl >= 0:
            raw = raw[:nl]
        return {"kind": "area", "name": raw.decode("cp1252").strip(), "min": list(vals[:3]), "max": list(vals[3:])}
    if nid == 50000:
        nul = b.find(b"\0")
        raw = b[:nul] if nul >= 0 else b
        return {"kind": "point", "text": raw.decode("cp1252").strip()}
    if nid == 62:
        assert len(b) >= 12, f"62 blob too short ({len(b)})"
        u0 = struct.unpack_from("<I", b, 0)[0]
        assert u0 == 1000, f"62 header {u0}"
        nul = b.find(b"\0", 12)
        if nul < 0:
            return None
        sub = b[12:nul].decode("ascii", errors="ignore")
        if sub == "particlesystem":
            lo = b.lower()
            cands = [x for x in (lo.find(b"data/", nul + 1), lo.find(b"data\\", nul + 1)) if x >= 0]
            assert cands, "62 particlesystem missing data path"
            start = min(cands)
            end = b.index(b"\0", start)
            return {"kind": "particles", "psys": b[start:end].decode("cp1252")}
        if sub == "sound":
            assert len(b) >= 89, f"62 sound blob too short ({len(b)})"
            max_dist, min_dist = struct.unpack_from("<2f", b, 54)
            count = struct.unpack_from("<I", b, 80)[0]
            mode = "loop" if b[84] == 0 else "random"
            assert len(b) >= 89 + 12 * count, f"62 sound truncated ({len(b)} < {89 + 12 * count})"
            entries = []
            for k in range(count):
                str_off, weight, delay = struct.unpack_from("<Iff", b, 89 + 12 * k)
                s0 = 18 + str_off
                assert s0 < len(b), f"62 sound string offset {s0} out of range"
                s1 = b.index(b"\0", s0)
                entries.append({"wav": b[s0:s1].decode("cp1252"), "weight": weight, "delay": delay})
            return {"kind": "sound", "mode": mode, "max_distance": max_dist, "min_distance": min_dist,
                    "entries": entries}
        return None
    if nid == 107:
        assert len(b) >= 16, f"107 blob too short ({len(b)})"
        u0, f1, f2, f3 = struct.unpack_from("<I3f", b, 0)
        return {"kind": "sun", "params": [u0, f1, f2, f3]}
    return None


def decoded_nodes(meshes):
    out = []
    for i, (m, w) in enumerate(zip(meshes, world_matrices(meshes))):
        for node in m["nodes"]:
            payload = node_payload(node)
            if payload is not None:
                out.append({"mesh": i, "id": node["id"], "world": list(compose(node["matrix"], w)), **payload})
    return out


def parse(d, base=0):
    u32 = lambda o: struct.unpack_from("<I", d, base + o)[0]
    m = {"version": u32(0), "ntri": u32(4), "nvert": u32(8)}
    assert m["version"] in (52, 53, 55), f"version {m['version']}"
    nt, nv = m["ntri"], m["nvert"]
    m["center"] = struct.unpack_from("<3f", d, base + 0x20)
    m["bbox"] = (struct.unpack_from("<3f", d, base + 0x2C), struct.unpack_from("<3f", d, base + 0x38))
    m["flags"] = flags = u32(0x4C)
    m["name"] = d[base + 0x50:d.index(b"\0", base + 0x50)].decode("cp1252")
    nuv, nsmooth, nnodes, n_b0, n_e8 = u32(0x74), u32(0x7C), u32(0x94), u32(0xB0), u32(0xE8)
    m["frames"] = frames = u32(0xC4)
    assert frames >= 1, "frame count"
    r = Reader(d, base + 0xF0)

    m["indices"] = r.arr("3H", nt)
    m["positions"] = r.arr("3f", nv * frames)  # Z-up; frame k = positions[k*nv:(k+1)*nv]
    # per triangle: material (index into _materials.mob, or NO_MATERIAL), 3 corners of
    # (uv index, smooth-normal index, ARGB color)
    m["tris"] = [(t[0], (t[1:4], t[4:7], t[7:10])) for t in r.arr("10I", nt)]
    m["uvs"] = r.arr("2f", nuv)
    if u32(0x10):
        m["face_normals"] = r.arr("3f", nt * frames)
    if nsmooth:
        assert flags & 0x400, "old smooth-normal layout"
        m["smooth"] = r.arr("3I", nsmooth)  # (vertex, first, end) into corner_refs
        m["corner_refs"] = r.arr("I", nt * 3)  # triangle << 2 | corner
        r.take(2 * nsmooth * frames)  # packed normals; we recompute from face normals instead
    if u32(0x8C):  # lightmap patches: triangle -> patch, then each patch's triangle list
        ptri, npatch = r.u32(), r.u32()
        assert ptri == nt, "patch triangle count"
        m["tri_patch"] = r.arr("I", ptri)
        counts = r.arr("I", npatch)
        r.take(4 * sum(c for (c,) in counts))
    if u32(0x90):
        m["smoothing_groups"] = r.arr("I", nt)

    nodes = []  # scene nodes: 3x4 matrix, type id, type-specific blob
    for _ in range(nnodes):
        matrix = struct.unpack("<12f", r.take(48))
        ident, blob_len = r.u32(), r.u32()
        nodes.append({"matrix": matrix, "id": ident, "blob": r.take(blob_len)})
    animated = r.arr("I", nnodes)  # all flags first, then each animated node's per-frame matrices
    for node, (anim,) in zip(nodes, animated):
        node["frames"] = r.take(48 * frames) if anim else None
    m["nodes"] = nodes
    m["child_refs"] = [ref for (ref,) in r.arr("I", n_b0)]  # see link_hierarchy
    assert all(ref < nnodes for ref in m["child_refs"]), "child slot out of range"
    if flags & 0x20000:
        lib = r.take(64)
        m["library"] = lib[:lib.index(b"\0")].decode("ascii")
        assert m["library"].lower().endswith("_materials.mob"), f"library name {lib[:16]!r}"
    if flags & 0x1000:
        r.take(2 * nv * frames)
    if flags & 0x2000:
        r.take(4 * n_e8)
    assert not flags & 0x4000, "flag 0x4000 sub-object not decoded"  # unused on the disc
    if flags & 0x8000:
        r.u32()
        for _ in range(r.u32()):
            r.take(76)
            for stride in (20, 24, 44, 16):
                r.take(stride * r.u32())
    if flags & 0x10000:  # skeleton: bones (116 B each), u16 table, keyframes
        nbones, key_size = r.u32(), 20
        if nbones == 100:  # newer layout tag
            nbones, key_size = r.u32(), 32
        _, nshort, nkeys = r.arr("3I", 1)[0]
        m["skeleton"] = (nbones, r.take(116 * nbones), r.take(2 * (nshort + 1)), r.take(key_size * nkeys))
    if flags & 0x40000:
        counts = r.arr("4I", 1)[0]
        for size, n in zip((4, 4, 4, 2), counts):
            r.take(size * n)
    if flags & 0x100000:
        r.take(4 * nnodes)
    m["lightmaps"] = []
    if m["version"] >= 54:
        for (present,) in r.arr("I", r.u32()):
            if present:  # header (nuv, ntri, 0, stride 8, 1.0f, 1.0f, ?), UVs, per triangle (page, uv a, b, c)
                h = r.arr("7I", 1)[0]
                assert h[3] == 8 and h[1] in (0, nt), "lightmap channel layout"
                uvs, recs = r.arr("2f", h[0]), r.arr("4H", h[1])
                assert all(max(x[1:]) < h[0] for x in recs), "lightmap uv index out of range"
                m["lightmaps"].append((uvs, recs))
    if m["version"] >= 55:
        if r.arr("8I", 1)[0][7]:
            r.take(0x58 + 4 * nv)
    m["end"] = r.pos

    for i, (a, b, c) in enumerate(m["indices"]):
        assert max(a, b, c) < nv, f"triangle {i} vertex index out of range"
    for _, corners in m["tris"]:
        for uv, smooth, _ in corners:
            assert uv < max(nuv, 1) and smooth < max(nsmooth, 1), "corner index out of range"
    return m


def find_file(dirpath, name):
    """Case-insensitive lookup: names inside game files don't match the disc's letter case."""
    for n in os.listdir(dirpath):
        if n.lower() == name.lower():
            return os.path.join(dirpath, n)


def write_obj(meshes, src, outdir):
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # sibling module, also under python -I
    import tex2png
    os.makedirs(outdir, exist_ok=True)
    base = os.path.splitext(os.path.basename(src))[0]
    textures = []
    mob = find_file(os.path.dirname(src), meshes[0]["library"])
    if mob:
        for i, (_, blob) in enumerate(tex2png.mob_entries(open(mob, "rb").read())):
            name, w, h, rgba = tex2png.texture(blob)
            textures.append(f"{i}.png")
            tex2png.write_png(os.path.join(outdir, textures[-1]), w, h, rgba)
    with open(os.path.join(outdir, base + ".mtl"), "w") as f:
        for i, t in enumerate(textures):
            f.write(f"newmtl mat{i}\nKd 1 1 1\nmap_Kd {t}\n\n")
    with open(os.path.join(outdir, base + ".obj"), "w") as f:
        f.write(f"mtllib {base}.mtl\n")
        v0 = t0 = 0
        for n, (m, w) in enumerate(zip(meshes, world_matrices(meshes))):
            f.write(f"o {n}_{m['name'].split(',')[0]}\n")
            for px, py, pz in m["positions"][:m["nvert"]]:
                x, y, z = (px * w[j] + py * w[3 + j] + pz * w[6 + j] + w[9 + j] for j in range(3))
                f.write(f"v {x} {z} {-y}\n")  # file is Z-up; OBJ is Y-up
            for u, v in m["uvs"]:
                f.write(f"vt {u} {1 - v}\n")
            last = None
            for (a, b, c), (mat, corners) in zip(m["indices"], m["tris"]):
                if mat != last:
                    f.write(f"usemtl mat{mat}\n" if mat < len(textures) else "usemtl none\n")
                    last = mat
                order = ((a, corners[0]), (c, corners[2]), (b, corners[1]))  # clockwise front faces -> OBJ's CCW
                f.write("f " + " ".join(f"{v0 + v + 1}/{t0 + cr[0] + 1}" for v, cr in order) + "\n")
            v0, t0 = v0 + m["nvert"], t0 + len(m["uvs"])
    return len(textures)


def manifest_row(m):
    """Counts plus MD5s of the raw bytes of each geometry section (re-packing the parsed values is exact)."""
    import hashlib
    md5 = lambda fmt, rows: hashlib.md5(b"".join(struct.pack("<" + fmt, *r) for r in rows)).hexdigest()
    return {"version": m["version"], "name": m["name"], "ntri": m["ntri"], "nvert": m["nvert"],
            "nuv": len(m["uvs"]), "frames": m["frames"], "flags": m["flags"], "library": m.get("library", ""),
            "indices_md5": md5("3H", m["indices"]), "positions_md5": md5("3f", m["positions"]),
            "tris_md5": md5("10I", [(mat, *c[0], *c[1], *c[2]) for mat, c in m["tris"]]),
            "uvs_md5": md5("2f", m["uvs"]), "lightmaps": len(m["lightmaps"]),
            "lightmap_md5": [md5("2f", uvs) + "/" + md5("4H", recs) for uvs, recs in m["lightmaps"]],
            "parent": m["parent"], "slot": m["slot"], "local": list(m["local"]), "end": m["end"]}


if __name__ == "__main__":
    if sys.argv[1] == "--manifest":
        import json
        for dirpath, _, names in sorted(os.walk(sys.argv[2])):
            for n in sorted(names):
                if n.lower().endswith(".mesh"):
                    p = os.path.join(dirpath, n)
                    for i, m in enumerate(parse_all(open(p, "rb").read())):
                        print(json.dumps({"file": os.path.relpath(p, sys.argv[2]), "index": i, **manifest_row(m)}))
        sys.exit(0)
    if sys.argv[1] == "--nodes":
        import json
        target = sys.argv[2]
        if os.path.isdir(target):
            for dirpath, _, names in sorted(os.walk(target)):
                for n in sorted(names):
                    if n.lower().endswith(".mesh"):
                        p = os.path.join(dirpath, n)
                        rel = os.path.relpath(p, target)
                        for row in decoded_nodes(parse_all(open(p, "rb").read())):
                            print(json.dumps({"source": rel, **row}))
        else:
            for row in decoded_nodes(parse_all(open(target, "rb").read())):
                print(json.dumps(row))
        sys.exit(0)
    if sys.argv[1] == "--check":
        ok = bad = 0
        for dirpath, _, names in sorted(os.walk(sys.argv[2])):
            for n in sorted(names):
                if n.lower().endswith(".mesh"):
                    p = os.path.join(dirpath, n)
                    try:
                        decoded_nodes(parse_all(open(p, "rb").read()))
                        ok += 1
                    except (AssertionError, struct.error, ValueError) as e:
                        bad += 1
                        print("FAIL", os.path.relpath(p, sys.argv[2]), e)
        print(f"{ok} ok, {bad} failed")
        sys.exit(1 if bad else 0)
    meshes = parse_all(open(sys.argv[1], "rb").read())
    ntex = write_obj(meshes, sys.argv[1], sys.argv[2])
    print(os.path.basename(sys.argv[1]), len(meshes), "meshes,", sum(m["ntri"] for m in meshes), "triangles,",
          ntex, "textures")
