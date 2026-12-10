#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Stick-figure + skinned vertex point-cloud preview for School Tycoon .mesh skeletons.

usage: skel_preview.py <file.mesh> --list-clips
       skel_preview.py <file.mesh> --out sheet.png [--clip Walk] [--frames 6] [--no-skin]
"""
import argparse
import math
import os
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mesh2obj


def quat_to_mat3_row(qx, qy, qz, qw):
    """Row-vector 3x3 rotation matrix matching .mesh's v' = v * M convention."""
    xx, yy, zz = qx * qx, qy * qy, qz * qz
    xy, xz, yz = qx * qy, qx * qz, qy * qz
    wx, wy, wz = qw * qx, qw * qy, qw * qz
    return (
        1.0 - 2.0 * (yy + zz), 2.0 * (xy + wz),       2.0 * (xz - wy),
        2.0 * (xy - wz),       1.0 - 2.0 * (xx + zz), 2.0 * (yz + wx),
        2.0 * (xz + wy),       2.0 * (yz - wx),       1.0 - 2.0 * (xx + yy),
    )


def _mul3(a, b):
    return tuple(sum(a[i * 3 + k] * b[k * 3 + j] for k in range(3)) for i in range(3) for j in range(3))


def _find_span(keys, t):
    lo, hi = 0, len(keys) - 1
    while lo + 1 < hi:
        mid = (lo + hi) // 2
        if keys[mid][0] <= t:
            lo = mid
        else:
            hi = mid
    k0, k1 = keys[lo], keys[hi]
    u = (t - k0[0]) * k0[1] if k0[1] > 0.0 else 0.0
    return k0, k1, max(0.0, min(1.0, u))


def sample_pos(keys, t):
    if not keys:
        return (0.0, 0.0, 0.0)
    if t <= keys[0][0]:
        return keys[0][2:5]
    if t >= keys[-1][0]:
        return keys[-1][2:5]
    k0, k1, u = _find_span(keys, t)
    return tuple(k0[2 + i] * (1.0 - u) + k1[2 + i] * u for i in range(3))


def _slerp(q0, q1, u):
    dot = sum(a * b for a, b in zip(q0, q1))
    if dot < 0.0:
        q1 = tuple(-b for b in q1)
        dot = -dot
    if dot > 0.9995:
        r = tuple(a * (1.0 - u) + b * u for a, b in zip(q0, q1))
        n = math.sqrt(sum(x * x for x in r)) or 1.0
        return tuple(x / n for x in r)
    th = math.acos(max(-1.0, min(1.0, dot)))
    s = math.sin(th)
    w0 = math.sin((1.0 - u) * th) / s
    w1 = math.sin(u * th) / s
    return tuple(a * w0 + b * w1 for a, b in zip(q0, q1))


def sample_rot(keys, t):
    if not keys:
        return (0.0, 0.0, 0.0, 1.0)
    if t <= keys[0][0]:
        return keys[0][2:6]
    if t >= keys[-1][0]:
        return keys[-1][2:6]
    k0, k1, u = _find_span(keys, t)
    return _slerp(k0[2:6], k1[2:6], u)


def sample_scale(keys, t):
    if not keys:
        return (1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0)
    if t <= keys[0][0]:
        return keys[0][2:11]
    if t >= keys[-1][0]:
        return keys[-1][2:11]
    k0, k1, u = _find_span(keys, t)
    return tuple(k0[2 + i] * (1.0 - u) + k1[2 + i] * u for i in range(9))


def match_tracks_to_bones(bones, tracks):
    """Maps bone index -> track dict, pairing duplicates (e.g. INTERNAL_BONE) in order."""
    by_name = {}
    for bi, b in enumerate(bones):
        by_name.setdefault(b["name"], []).append(bi)
    seen = {}
    mapping = {}
    for tr in tracks:
        nm = tr["name"]
        idx_list = by_name.get(nm)
        if not idx_list:
            continue
        occ = seen.get(nm, 0)
        if occ < len(idx_list):
            mapping[idx_list[occ]] = tr
            seen[nm] = occ + 1
    return mapping


def eval_pose(bones, track_map, frame):
    """Computes world 3x4 row-vector matrices for all bones at rest (frame=None) or at a timeline frame."""
    world = [None] * len(bones)

    def get_world(bi):
        if world[bi] is not None:
            return world[bi]
        b = bones[bi]
        rest = b["matrix"]
        if frame is not None and bi in track_map:
            tr = track_map[bi]
            t = max(0.0, min(tr["duration"], frame / tr["fps"]))
            dp = sample_pos(tr["pos"], t)
            dq = sample_rot(tr["rot"], t)
            dR = quat_to_mat3_row(*dq)
            if tr["scale"]:
                dR = _mul3(sample_scale(tr["scale"], t), dR)
            local = mesh2obj.compose(dR + dp, rest)
        else:
            local = rest
        par = b["parent"]
        world[bi] = local if par < 0 else mesh2obj.compose(local, get_world(par))
        return world[bi]

    for i in range(len(bones)):
        get_world(i)
    return world


def skin_vertices(skel, bone_world):
    """Evaluates posed vertex positions from Flag 0x10000 bone-local skinning influences."""
    offsets = skel["offsets"]
    infs = skel["influences"]
    out = []
    for v in range(len(offsets) - 1):
        s, e = offsets[v], offsets[v + 1]
        px = py = pz = 0.0
        for k in range(s, e):
            inf = infs[k]
            lx, ly, lz = inf["pos"]
            w = inf["weight"]
            bw = bone_world[inf["bone"]]
            px += (lx * bw[0] + ly * bw[3] + lz * bw[6] + bw[9]) * w
            py += (lx * bw[1] + ly * bw[4] + lz * bw[7] + bw[10]) * w
            pz += (lx * bw[2] + ly * bw[5] + lz * bw[8] + bw[11]) * w
        out.append((px, py, pz))
    return out


def active_bone_indices(bones):
    """Selects character rig bones (Bip01* excluding Footsteps if present; else non-prop bones)."""
    bip = [i for i, b in enumerate(bones) if b["name"].startswith("Bip01") and b["name"] != "Bip01 Footsteps"]
    if bip:
        return set(bip)
    return {i for i, b in enumerate(bones) if i > 0 and not b["name"].startswith("JOINT_")}


def bone_color(name):
    if " L " in name:
        return (70, 175, 255)
    if " R " in name:
        return (255, 115, 70)
    return (85, 230, 145)


def find_clip(clips, name):
    for c in clips:
        if c["name"].lower() == name.lower():
            return c
    return None


def clip_frame_range(clip):
    for seg in clip["segments"]:
        if seg["type"] == 1:
            return seg["start_frame"], seg["frames"], seg["fps"]
    raise ValueError(f"clip {clip['name']!r} has no type-1 animation segment")


def render_contact_sheet(mesh_path, clip_name, nframes, out_path, draw_skin=True):
    meshes = mesh2obj.parse_all(open(mesh_path, "rb").read())
    m = meshes[0]
    assert "skeleton" in m, f"{mesh_path}: root mesh has no skeleton (flag 0x10000)"
    skel = m["skeleton"]
    bones = skel["bones"]
    tracks = m.get("tracks", [])
    track_map = match_tracks_to_bones(bones, tracks)

    clips = [c for mi, cs in mesh2obj.decoded_clips(meshes) if mi == 0 for c in cs]
    clip = find_clip(clips, clip_name)
    if clip is None:
        avail = ", ".join(c["name"] for c in clips)
        raise SystemExit(f"clip {clip_name!r} not found; available: {avail}")
    start_fr, count_fr, play_fps = clip_frame_range(clip)

    # Rest pose + N evenly spaced frames across the cycle
    step = count_fr / float(nframes) if nframes > 0 else 0.0
    poses = [("Rest", None)]
    for i in range(nframes):
        fr = start_fr + i * step
        poses.append((f"f {fr:.1f}", fr))

    rig = active_bone_indices(bones)
    evaluated = []
    all_pts = []
    for label, fr in poses:
        bw = eval_pose(bones, track_map, fr)
        verts = skin_vertices(skel, bw) if draw_skin else []
        evaluated.append((label, bw, verts))
        for bi in rig:
            all_pts.append(bw[bi][9:12])
        all_pts.extend(verts)

    # Compute shared orthographic framing across all panels so motion & height stay comparable
    xs = [p[0] for p in all_pts]
    ys = [p[1] for p in all_pts]
    zs = [p[2] for p in all_pts]
    cx = 0.5 * (min(xs) + max(xs))
    cy = 0.5 * (min(ys) + max(ys))
    z_min = min(-0.15, min(zs) - 0.1)
    z_max = max(zs) + 0.15
    h_span = max(max(xs) - min(xs), max(ys) - min(ys), 1.0) + 0.35
    v_span = max(z_max - z_min, 1.0)

    cell_w, cell_h = 240, 320
    header_h = 56
    ncols = len(evaluated)
    img_w = ncols * cell_w
    img_h = header_h + 2 * cell_h
    scale = min((cell_w - 28) / h_span, (cell_h - 40) / v_span)

    bg = (22, 25, 32)
    img = Image.new("RGB", (img_w, img_h), bg)
    draw = ImageDraw.Draw(img)

    title = (f"{os.path.basename(mesh_path)}  |  clip: {clip['name']} "
             f"(frames {start_fr}..{start_fr + count_fr}, {play_fps:.0f} fps, {clip['duration']:.3f}s)  |  "
             f"bones: {len(bones)} ({len(rig)} rig), tracks: {len(tracks)}")
    legend = "Row 1: Side (+X forward -> right, +Z up)    Row 2: Front (+Y left -> right, +Z up)    Left=Blue  Right=Orange  Spine=Green  Skin=Gray"
    draw.text((12, 10), title, fill=(235, 240, 248))
    draw.text((12, 30), legend, fill=(165, 175, 195))
    draw.line([(0, header_h - 1), (img_w, header_h - 1)], fill=(55, 62, 76))

    views = [
        ("Side", lambda p: (p[0] - cx, p[2])),
        ("Front", lambda p: (p[1] - cy, p[2])),
    ]

    for row_idx, (vname, proj) in enumerate(views):
        y0 = header_h + row_idx * cell_h
        for col_idx, (label, bw, verts) in enumerate(evaluated):
            x0 = col_idx * cell_w
            draw.rectangle([x0, y0, x0 + cell_w - 1, y0 + cell_h - 1], outline=(42, 47, 58))

            def to_px(p3):
                u, z = proj(p3)
                sx = x0 + cell_w * 0.5 + u * scale
                sy = y0 + cell_h - 22 - (z - z_min) * scale
                return (sx, sy)

            # Ground plane line (z = 0) and vertical reference line
            _, gy = to_px((cx, cy, 0.0))
            draw.line([(x0 + 8, gy), (x0 + cell_w - 8, gy)], fill=(65, 72, 86), width=1)
            gx, _ = to_px((cx, cy, 0.0))
            draw.line([(gx, y0 + 24), (gx, y0 + cell_h - 10)], fill=(36, 40, 50), width=1)

            # Skinned mesh point cloud underneath the stick figure
            if draw_skin:
                for vp in verts:
                    sx, sy = to_px(vp)
                    ix, iy = int(round(sx)), int(round(sy))
                    if x0 + 2 <= ix < x0 + cell_w - 2 and y0 + 2 <= iy < y0 + cell_h - 2:
                        draw.rectangle([ix, iy, ix + 1, iy + 1], fill=(170, 180, 198))

            # Stick figure bones (parent -> child within the rig)
            for bi in rig:
                par = bones[bi]["parent"]
                if par in rig:
                    p0 = to_px(bw[par][9:12])
                    p1 = to_px(bw[bi][9:12])
                    draw.line([p0, p1], fill=bone_color(bones[bi]["name"]), width=3)

            # Joint dots
            for bi in rig:
                sx, sy = to_px(bw[bi][9:12])
                col = bone_color(bones[bi]["name"])
                r = 4 if bones[bi]["name"].endswith("Head") else 2
                draw.ellipse([sx - r, sy - r, sx + r, sy + r], fill=col, outline=(18, 20, 26))

            draw.text((x0 + 8, y0 + 6), f"{vname} | {label}", fill=(215, 222, 234))

    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    img.save(out_path)
    return len(clips), len(bones), len(tracks)


def main():
    ap = argparse.ArgumentParser(description="Preview a School Tycoon .mesh skeleton animation as a contact sheet.")
    ap.add_argument("mesh", help="Path to .mesh file")
    ap.add_argument("--list-clips", action="store_true", help="List animation clips in the mesh and exit")
    ap.add_argument("--clip", default="Walk", help="Clip name to render (default: Walk)")
    ap.add_argument("--frames", type=int, default=6, help="Number of evenly spaced clip frames (default: 6)")
    ap.add_argument("--out", help="Output PNG path")
    ap.add_argument("--no-skin", action="store_true", help="Omit skinned mesh vertex point cloud")
    args = ap.parse_args()

    if args.list_clips:
        meshes = mesh2obj.parse_all(open(args.mesh, "rb").read())
        for mi, clips in mesh2obj.decoded_clips(meshes):
            print(f"Mesh {mi} ({meshes[mi]['name']}): {len(clips)} clips")
            for c in clips:
                segs = [s for s in c["segments"] if s["type"] == 1]
                rng = f"frames {segs[0]['start_frame']}..{segs[0]['start_frame'] + segs[0]['frames']} @ {segs[0]['fps']:.0f}fps" if segs else "(no type-1)"
                print(f"  {c['name']:24s} mode={c['mode']} dur={c['duration']:.3f}s  {rng}")
        return

    if not args.out:
        ap.error("--out is required unless --list-clips is set")
    nclips, nbones, ntracks = render_contact_sheet(args.mesh, args.clip, args.frames, args.out, not args.no_skin)
    print(f"Wrote {args.out} ({nbones} bones, {ntracks} tracks, {nclips} clips, clip={args.clip!r}, {args.frames} frames + rest)")


if __name__ == "__main__":
    main()
