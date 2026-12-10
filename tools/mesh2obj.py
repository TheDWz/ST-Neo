#!/usr/bin/env python3
"""Reference parser for School Tycoon .mesh files (versions 52, 53, 55). Layout: docs/formats.md.
usage: mesh2obj.py in.mesh outdir/      (OBJ + MTL + decoded textures from the mesh's _materials.mob)
       mesh2obj.py --check <root>       (parse every .mesh under root strictly, report failures)
       mesh2obj.py --manifest <root>    (one JSON line per mesh: counts and section hashes, the importer's oracle)
       mesh2obj.py --nodes <file|root>  (one JSON line per decoded scene node)
       mesh2obj.py --skeleton <file|root> (one JSON line per mesh with bones, tracks or clips)"""
import math, os, struct, sys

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


def decode_clips(node):
    """Decodes a type-63 scene node (animation clip table) into a list of clip dicts."""
    assert node["id"] == 63, f"expected node id 63, got {node['id']}"
    b = node["blob"]
    assert len(b) >= 4, f"63 blob too short ({len(b)})"
    count, flag = struct.unpack_from("<HH", b, 0)
    assert flag in (0, 1), f"63 header flag {flag}"
    assert len(b) == 4 + count * 100, f"63 blob size {len(b)} != 4 + {count}*100"
    recs = []
    for k in range(count):
        rec = b[4 + k * 100:4 + (k + 1) * 100]
        nul = rec[:64].find(b"\0")
        name = rec[:nul].decode("cp1252") if nul >= 0 else rec[:64].decode("cp1252")
        u0, rtype, mode, start, nframes, fps, dur, inv_dur, u8 = struct.unpack_from("<5I3fI", rec, 64)
        assert u0 == 0, f"63 record[{k}] u0={u0}"
        assert rtype in (1, 2, 3, 4), f"63 record[{k}] type={rtype}"
        assert mode in (0, 1, 2, 3, 4), f"63 record[{k}] mode={mode}"
        recs.append({"name": name, "type": rtype, "mode": mode, "start_frame": start, "frames": nframes,
                     "fps": fps, "duration": dur, "inv_duration": inv_dur, "arg": u8})
    clips, i = [], 0
    while i < count:
        g = recs[i]
        assert g["type"] == 4, f"63 top-level record[{i}] type={g['type']} (expected 4)"
        nch = g["arg"]
        assert i + 1 + nch <= count, f"63 group[{i}] child count {nch} exceeds {count}"
        children = recs[i + 1:i + 1 + nch]
        clip = {"name": g["name"], "mode": g["mode"], "duration": g["duration"], "segments": []}
        for ch in children:
            seg = {"type": ch["type"], "mode": ch["mode"], "start_frame": ch["start_frame"],
                   "frames": ch["frames"], "fps": ch["fps"], "duration": ch["duration"]}
            if ch["name"]:
                seg["name"] = ch["name"]
            if ch["arg"]:
                seg["arg"] = ch["arg"]
            clip["segments"].append(seg)
        clips.append(clip)
        i += 1 + nch
    return clips


def decoded_clips(meshes):
    """Returns (mesh_index, clips) for every mesh holding a type-63 clip-table node."""
    out = []
    for i, m in enumerate(meshes):
        for node in m["nodes"]:
            if node["id"] == 63:
                out.append((i, decode_clips(node)))
    return out


def _check_keyframes(keys, label):
    for i in range(len(keys) - 1):
        assert keys[i][0] <= keys[i + 1][0] + 1e-5, f"{label} timestamps out of order"


def _parse_tracks(r):
    """Flag 0x8000: keyframe animation tracks (pos, rot, 3x3 scale, visibility)."""
    u0, n = r.u32(), r.u32()
    assert u0 == 1, f"0x8000 header u0={u0}"
    tracks = []
    for _ in range(n):
        hdr = r.take(76)
        nul = hdr[:64].find(b"\0")
        name = hdr[:nul].decode("cp1252") if nul >= 0 else hdr[:64].decode("cp1252")
        dur, fps, dt = struct.unpack_from("<3f", hdr, 64)
        assert fps > 0.0 and dur >= 0.0, f"track {name!r} bad timing ({dur}, {fps}, {dt})"
        pos = r.arr("5f", r.u32())
        rot = r.arr("6f", r.u32())
        scale = r.arr("11f", r.u32())
        vis = r.arr("4f", r.u32())
        _check_keyframes(pos, f"track {name!r} pos")
        _check_keyframes(rot, f"track {name!r} rot")
        _check_keyframes(scale, f"track {name!r} scale")
        _check_keyframes(vis, f"track {name!r} vis")
        for k in rot:
            ql = math.sqrt(k[2] * k[2] + k[3] * k[3] + k[4] * k[4] + k[5] * k[5])
            assert abs(ql - 1.0) < 1e-2, f"track {name!r} non-unit quaternion (len={ql})"
        tracks.append({"name": name, "duration": dur, "fps": fps, "dt": dt,
                       "pos": pos, "rot": rot, "scale": scale, "vis": vis})
    return tracks


def _parse_skeleton(r, nv):
    """Flag 0x10000: bone hierarchy (116 B each) + per-vertex CSR skinning influences (32 or 20 B)."""
    nbones, tagged, rec_size = r.u32(), False, 20
    if nbones == 100:  # tagged layout with bone-local normals (all 90 skinned meshes on the disc)
        nbones, tagged, rec_size = r.u32(), True, 32
    max_inf, nvert_skin, ninf = r.arr("3I", 1)[0]
    assert nvert_skin == nv, f"skeleton vertex count {nvert_skin} != {nv}"
    bones = []
    for bi in range(nbones):
        br = r.take(116)
        mat = struct.unpack_from("<12f", br, 0)
        parent = struct.unpack_from("<i", br, 48)[0]
        assert -1 <= parent < nbones, f"bone[{bi}] parent {parent} out of range ({nbones})"
        nul = br[52:112].find(b"\0")
        name = br[52:52 + nul].decode("cp1252") if nul >= 0 else br[52:112].decode("cp1252")
        bones.append({"name": name, "parent": parent, "matrix": mat})
    offsets = [x for (x,) in r.arr("H", nvert_skin + 1)]
    assert offsets[0] == 0 and offsets[-1] == ninf, f"skin offsets bounds ({offsets[0]}, {offsets[-1]} vs {ninf})"
    hi_inf = 0
    for v in range(nvert_skin):
        cnt = offsets[v + 1] - offsets[v]
        assert cnt >= 0, f"skin offsets decrease at vertex {v}"
        if cnt > hi_inf:
            hi_inf = cnt
    assert hi_inf == max_inf, f"skin max_influences {max_inf} != {hi_inf}"
    influences = []
    if rec_size == 32:
        for bidx, _pad, nx, ny, nz, lx, ly, lz, w in r.arr("HH7f", ninf):
            assert bidx < nbones, f"skin bone index {bidx} >= {nbones}"
            nl = math.sqrt(nx * nx + ny * ny + nz * nz)
            assert abs(nl - 1.0) < 1e-2, f"skin non-unit normal (len={nl})"
            influences.append({"bone": bidx, "normal": (nx, ny, nz), "pos": (lx, ly, lz), "weight": w})
    else:
        for bidx, _pad, lx, ly, lz, w in r.arr("HH4f", ninf):
            assert bidx < nbones, f"skin bone index {bidx} >= {nbones}"
            influences.append({"bone": bidx, "pos": (lx, ly, lz), "weight": w})
    for v in range(nvert_skin):
        if offsets[v + 1] > offsets[v]:
            wsum = sum(influences[k]["weight"] for k in range(offsets[v], offsets[v + 1]))
            assert abs(wsum - 1.0) < 1e-3, f"vertex {v} skin weight sum {wsum}"
    return {"tagged": tagged, "max_influences": max_inf, "bones": bones,
            "offsets": offsets, "influences": influences}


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
        m["tracks"] = _parse_tracks(r)
    if flags & 0x10000:  # skeleton + vertex skinning: bones (116 B), (V+1) u16 offsets, influences (32/20 B)
        m["skeleton"] = _parse_skeleton(r, nv)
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


def skeleton_rows(meshes):
    """Summaries of bones, skinning, animation tracks and clips for every animated/skinned mesh."""
    clips_by_mesh = {}
    for mi, clips in decoded_clips(meshes):
        clips_by_mesh.setdefault(mi, []).extend(clips)
    out = []
    for i, m in enumerate(meshes):
        skel = m.get("skeleton")
        tracks = m.get("tracks")
        clips = clips_by_mesh.get(i)
        if skel is None and tracks is None and clips is None:
            continue
        row = {"mesh": i, "name": m["name"]}
        if skel is not None:
            row["bones"] = [{"index": bi, "name": b["name"], "parent": b["parent"], "matrix": list(b["matrix"])}
                            for bi, b in enumerate(skel["bones"])]
            row["skin"] = {"vertices": len(skel["offsets"]) - 1, "influences": len(skel["influences"]),
                           "max_influences": skel["max_influences"], "tagged": skel["tagged"]}
        if tracks is not None:
            row["tracks"] = [{"name": t["name"], "duration": t["duration"], "fps": t["fps"],
                              "pos_keys": len(t["pos"]), "rot_keys": len(t["rot"]),
                              "scale_keys": len(t["scale"]), "vis_keys": len(t["vis"])} for t in tracks]
        if clips is not None:
            row["clips"] = clips
        out.append(row)
    return out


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
    if sys.argv[1] == "--skeleton":
        import json
        target = sys.argv[2]
        if os.path.isdir(target):
            for dirpath, _, names in sorted(os.walk(target)):
                for n in sorted(names):
                    if n.lower().endswith(".mesh"):
                        p = os.path.join(dirpath, n)
                        rel = os.path.relpath(p, target)
                        for row in skeleton_rows(parse_all(open(p, "rb").read())):
                            print(json.dumps({"source": rel, **row}))
        else:
            for row in skeleton_rows(parse_all(open(target, "rb").read())):
                print(json.dumps(row))
        sys.exit(0)
    if sys.argv[1] == "--check":
        ok = bad = 0
        for dirpath, _, names in sorted(os.walk(sys.argv[2])):
            for n in sorted(names):
                if n.lower().endswith(".mesh"):
                    p = os.path.join(dirpath, n)
                    try:
                        ms = parse_all(open(p, "rb").read())
                        decoded_nodes(ms)
                        decoded_clips(ms)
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
