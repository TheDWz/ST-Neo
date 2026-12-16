class_name MeshAnimations
## The animation side of MeshBuilder: AnimationPlayer clips (bone, node and visibility tracks) built from MeshDecoder's
## clips and keyframe tracks, and put back on a scene load_glb() reads, where glTF dropped what Godot needs (clip loop
## modes, rest-pose tracks). Format: docs/formats.md, "Meshes .mesh".

const _CLIP_LOOPS_KEY := "st_clip_loops"


static func _quat_to_godot(qx: float, qy: float, qz: float, qw: float) -> Quaternion:
	return Quaternion(qx, qz, -qy, qw).normalized()


static func _quat_to_mat3_row(qx: float, qy: float, qz: float, qw: float) -> PackedFloat32Array:
	var xx := qx * qx
	var yy := qy * qy
	var zz := qz * qz
	var xy := qx * qy
	var xz := qx * qz
	var yz := qy * qz
	var wx := qw * qx
	var wy := qw * qy
	var wz := qw * qz
	return PackedFloat32Array([
		1.0 - 2.0 * (yy + zz), 2.0 * (xy + wz),       2.0 * (xz - wy),
		2.0 * (xy - wz),       1.0 - 2.0 * (xx + zz), 2.0 * (yz + wx),
		2.0 * (xz + wy),       2.0 * (yz - wx),       1.0 - 2.0 * (xx + yy),
	])


static func _mul3(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(9)
	for i in 3:
		for j in 3:
			out[i * 3 + j] = a[i * 3] * b[j] + a[i * 3 + 1] * b[3 + j] + a[i * 3 + 2] * b[6 + j]
	return out


static func _find_span(keys: PackedFloat32Array, stride: int, t: float) -> int:
	var lo := 0
	var hi := (keys.size() / stride) - 1
	while lo + 1 < hi:
		var mid := (lo + hi) >> 1
		if keys[mid * stride] <= t:
			lo = mid
		else:
			hi = mid
	return lo


static func _sample_pos(keys: PackedFloat32Array, t: float) -> Vector3:
	var count := keys.size() / 5
	if count == 0:
		return Vector3.ZERO
	if count == 1 or t <= keys[0]:
		return Vector3(keys[2], keys[3], keys[4])
	var last := (count - 1) * 5
	if t >= keys[last]:
		return Vector3(keys[last + 2], keys[last + 3], keys[last + 4])
	var lo := _find_span(keys, 5, t)
	var k0 := lo * 5
	var k1 := (lo + 1) * 5
	var inv_dt := keys[k0 + 1]
	var u := clampf((t - keys[k0]) * inv_dt, 0.0, 1.0) if inv_dt > 0.0 else 0.0
	return Vector3(
		lerpf(keys[k0 + 2], keys[k1 + 2], u),
		lerpf(keys[k0 + 3], keys[k1 + 3], u),
		lerpf(keys[k0 + 4], keys[k1 + 4], u),
	)


static func _sample_rot_file(keys: PackedFloat32Array, t: float) -> Quaternion:
	var count := keys.size() / 6
	if count == 0:
		return Quaternion.IDENTITY
	if count == 1 or t <= keys[0]:
		return Quaternion(keys[2], keys[3], keys[4], keys[5]).normalized()
	var last := (count - 1) * 6
	if t >= keys[last]:
		return Quaternion(keys[last + 2], keys[last + 3], keys[last + 4], keys[last + 5]).normalized()
	var lo := _find_span(keys, 6, t)
	var k0 := lo * 6
	var k1 := (lo + 1) * 6
	var inv_dt := keys[k0 + 1]
	var u := clampf((t - keys[k0]) * inv_dt, 0.0, 1.0) if inv_dt > 0.0 else 0.0
	var q0 := Quaternion(keys[k0 + 2], keys[k0 + 3], keys[k0 + 4], keys[k0 + 5]).normalized()
	var q1 := Quaternion(keys[k1 + 2], keys[k1 + 3], keys[k1 + 4], keys[k1 + 5]).normalized()
	return q0.slerp(q1, u)


static func _sample_rot_godot(keys: PackedFloat32Array, t: float) -> Quaternion:
	var q := _sample_rot_file(keys, t)
	return _quat_to_godot(q.x, q.y, q.z, q.w)


static func _sample_scale(keys: PackedFloat32Array, t: float) -> PackedFloat32Array:
	var count := keys.size() / 11
	if count == 0:
		return PackedFloat32Array([1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0])
	if count == 1 or t <= keys[0]:
		return keys.slice(2, 11)
	var last := (count - 1) * 11
	if t >= keys[last]:
		return keys.slice(last + 2, last + 11)
	var lo := _find_span(keys, 11, t)
	var k0 := lo * 11
	var k1 := (lo + 1) * 11
	var inv_dt := keys[k0 + 1]
	var u := clampf((t - keys[k0]) * inv_dt, 0.0, 1.0) if inv_dt > 0.0 else 0.0
	var out := PackedFloat32Array()
	out.resize(9)
	for j in 9:
		out[j] = lerpf(keys[k0 + 2 + j], keys[k1 + 2 + j], u)
	return out


static func _sample_vis(keys: PackedFloat32Array, t: float) -> float:
	var count := keys.size() / 4
	if count == 0:
		return 1.0
	if t <= keys[0]:
		return keys[2]
	var last := (count - 1) * 4
	if t >= keys[last]:
		return keys[last + 3]
	var lo := _find_span(keys, 4, t)
	var k0 := lo * 4
	var inv_dt := keys[k0 + 1]
	var u := clampf((t - keys[k0]) * inv_dt, 0.0, 1.0) if inv_dt > 0.0 else 0.0
	return lerpf(keys[k0 + 2], keys[k0 + 3], u)


static func _pos_track_is_identity(keys: PackedFloat32Array) -> bool:
	var count := keys.size() / 5
	for i in count:
		var k := i * 5
		if absf(keys[k + 2]) > 1e-4 or absf(keys[k + 3]) > 1e-4 or absf(keys[k + 4]) > 1e-4:
			return false
	return true


static func _rot_track_is_identity(keys: PackedFloat32Array) -> bool:
	var count := keys.size() / 6
	for i in count:
		var k := i * 6
		if absf(keys[k + 5]) < 1.0 - 1e-5:
			return false
	return true


static func _scale_track_is_identity(keys: PackedFloat32Array) -> bool:
	var count := keys.size() / 11
	for i in count:
		var k := i * 11
		for r in 3:
			for c in 3:
				var expected := 1.0 if r == c else 0.0
				if absf(keys[k + 2 + r * 3 + c] - expected) > 1e-4:
					return false
	return true


static func _pick_mesh_track(mesh: Dictionary) -> Dictionary:
	var tracks: Array = mesh.get("tracks", [])
	if tracks.is_empty():
		return {}
	if tracks.size() == 1:
		return tracks[0] as Dictionary
	var mname := String(mesh["name"])
	for tr_var in tracks:
		var tr: Dictionary = tr_var
		if String(tr["name"]) == mname:
			return tr
	return tracks[0] as Dictionary


static func _clip_loop_mode(mode: int) -> Animation.LoopMode:
	match mode:
		1:
			return Animation.LOOP_LINEAR
		2, 3:
			return Animation.LOOP_PINGPONG
		_:
			return Animation.LOOP_NONE


static func _first_type1_segment(clip: Dictionary) -> Dictionary:
	for seg_var in clip.get("segments", []) as Array:
		var seg: Dictionary = seg_var
		if int(seg.get("type", 0)) == 1:
			return seg
	return {}


static func _collect_times_in_range(keys: PackedFloat32Array, stride: int, t0: float, t1: float) -> PackedFloat32Array:
	var out := PackedFloat32Array([t0])
	var count := keys.size() / stride
	for i in count:
		var kt := keys[i * stride]
		if kt > t0 + 1e-5 and kt < t1 - 1e-5:
			if out.is_empty() or kt - out[out.size() - 1] > 1e-5:
				out.append(kt)
	if t1 > t0 + 1e-5:
		out.append(t1)
	return out


static func _merge_sorted_times(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var i := 0
	var j := 0
	while i < a.size() or j < b.size():
		var t: float
		if j >= b.size() or (i < a.size() and a[i] <= b[j]):
			t = a[i]
			i += 1
		else:
			t = b[j]
			j += 1
		if out.is_empty() or t - out[out.size() - 1] > 1e-5:
			out.append(t)
	return out


static func _src_to_anim_time(t_src: float, tr_fps: float, start_frame: int, play_fps: float,
		clip_dur: float, reverse: bool) -> float:
	var ta := (t_src * tr_fps - float(start_frame)) / play_fps
	if reverse:
		ta = clip_dur - ta
	return clampf(ta, 0.0, clip_dur)


# gdlint: ignore=function-arguments-number
static func _add_transform_tracks(anim: Animation, target_path: NodePath, rest_mat: PackedFloat32Array,
		tr: Dictionary, start_frame: int, frames: int, play_fps: float, clip_dur: float,
		reverse: bool, time_offset: float, allow_vis: bool, vis_path: NodePath,
		track_flags: Dictionary) -> void:
	var tr_fps := float(tr["fps"])
	var tr_dur := float(tr["duration"])
	var pos_keys: PackedFloat32Array = tr["pos"]
	var rot_keys: PackedFloat32Array = tr["rot"]
	var scale_keys: PackedFloat32Array = tr["scale"]
	var vis_keys: PackedFloat32Array = tr["vis"]

	var has_pos := bool(track_flags["pos"])
	var has_rot := bool(track_flags["rot"])
	var has_scale := bool(track_flags["scale"])
	var has_vis := allow_vis and bool(track_flags["vis"])
	if not (has_pos or has_rot or has_scale or has_vis):
		return

	var t_src_start := clampf(float(start_frame) / tr_fps, 0.0, tr_dur)
	var t_src_end := t_src_start if frames <= 1 else clampf(float(start_frame + frames) / tr_fps, 0.0, tr_dur)
	var rest_xf := MeshBuilder.local_to_transform(rest_mat)
	var rest_q := rest_xf.basis.orthonormalized().get_rotation_quaternion()

	if has_pos:
		var tid := anim.find_track(target_path, Animation.TYPE_POSITION_3D)
		if tid == -1:
			tid = anim.add_track(Animation.TYPE_POSITION_3D)
			anim.track_set_path(tid, target_path)
		if frames <= 1 or t_src_end <= t_src_start + 1e-6:
			var p := rest_xf.origin + rest_xf.basis * MeshBuilder.to_godot(_sample_pos(pos_keys, t_src_start))
			anim.position_track_insert_key(tid, time_offset, p)
			anim.position_track_insert_key(tid, time_offset + clip_dur, p)
		else:
			var times := _collect_times_in_range(pos_keys, 5, t_src_start, t_src_end)
			var n := times.size()
			for idx in n:
				var ts := times[n - 1 - idx] if reverse else times[idx]
				var ta := time_offset + _src_to_anim_time(ts, tr_fps, start_frame, play_fps, clip_dur, reverse)
				var p := rest_xf.origin + rest_xf.basis * MeshBuilder.to_godot(_sample_pos(pos_keys, ts))
				anim.position_track_insert_key(tid, ta, p)

	if has_scale:
		var rtid := anim.find_track(target_path, Animation.TYPE_ROTATION_3D)
		if rtid == -1:
			rtid = anim.add_track(Animation.TYPE_ROTATION_3D)
			anim.track_set_path(rtid, target_path)
		var stid := anim.find_track(target_path, Animation.TYPE_SCALE_3D)
		if stid == -1:
			stid = anim.add_track(Animation.TYPE_SCALE_3D)
			anim.track_set_path(stid, target_path)
		var times: PackedFloat32Array
		if frames <= 1 or t_src_end <= t_src_start + 1e-6:
			times = PackedFloat32Array([t_src_start])
		else:
			var r_times := _collect_times_in_range(rot_keys, 6, t_src_start, t_src_end)
			var s_times := _collect_times_in_range(scale_keys, 11, t_src_start, t_src_end)
			times = _merge_sorted_times(r_times, s_times)
		var n := times.size()
		for idx in n:
			var ts := times[n - 1 - idx] if reverse else times[idx]
			var ta := time_offset + (0.0 if n == 1 else _src_to_anim_time(ts, tr_fps, start_frame, play_fps, clip_dur, reverse))
			var dq := _sample_rot_file(rot_keys, ts)
			var dr := _mul3(_sample_scale(scale_keys, ts), _quat_to_mat3_row(dq.x, dq.y, dq.z, dq.w))
			var m_delta := PackedFloat32Array([
				dr[0], dr[1], dr[2],
				dr[3], dr[4], dr[5],
				dr[6], dr[7], dr[8],
				0.0, 0.0, 0.0,
			])
			var m_local := MeshDecoder.compose(m_delta, rest_mat)
			var xf := MeshBuilder.local_to_transform(m_local)
			var sc := xf.basis.get_scale()
			var q := Quaternion.IDENTITY if absf(xf.basis.determinant()) <= 1e-12 \
					else xf.basis.orthonormalized().get_rotation_quaternion()
			anim.rotation_track_insert_key(rtid, ta, q)
			anim.scale_track_insert_key(stid, ta, sc)
			if n == 1:
				anim.rotation_track_insert_key(rtid, time_offset + clip_dur, q)
				anim.scale_track_insert_key(stid, time_offset + clip_dur, sc)
	elif has_rot:
		var rtid := anim.find_track(target_path, Animation.TYPE_ROTATION_3D)
		if rtid == -1:
			rtid = anim.add_track(Animation.TYPE_ROTATION_3D)
			anim.track_set_path(rtid, target_path)
		if frames <= 1 or t_src_end <= t_src_start + 1e-6:
			var q := (rest_q * _sample_rot_godot(rot_keys, t_src_start)).normalized()
			anim.rotation_track_insert_key(rtid, time_offset, q)
			anim.rotation_track_insert_key(rtid, time_offset + clip_dur, q)
		else:
			var times := _collect_times_in_range(rot_keys, 6, t_src_start, t_src_end)
			var n := times.size()
			for idx in n:
				var ts := times[n - 1 - idx] if reverse else times[idx]
				var ta := time_offset + _src_to_anim_time(ts, tr_fps, start_frame, play_fps, clip_dur, reverse)
				var q := (rest_q * _sample_rot_godot(rot_keys, ts)).normalized()
				anim.rotation_track_insert_key(rtid, ta, q)

	if has_vis:
		_add_vis_track(anim, vis_path, vis_keys, tr_fps, start_frame, frames, play_fps, clip_dur,
				reverse, time_offset, t_src_start, t_src_end)


# gdlint: ignore=function-arguments-number
static func _add_vis_track(anim: Animation, vis_path: NodePath, vis_keys: PackedFloat32Array,
		tr_fps: float, start_frame: int, frames: int, play_fps: float, clip_dur: float,
		reverse: bool, time_offset: float, t_src_start: float, t_src_end: float) -> void:
	var vtid := anim.find_track(vis_path, Animation.TYPE_VALUE)
	if vtid == -1:
		vtid = anim.add_track(Animation.TYPE_VALUE)
		anim.track_set_path(vtid, vis_path)
		anim.track_set_interpolation_type(vtid, Animation.INTERPOLATION_NEAREST)

	if frames <= 1 or t_src_end <= t_src_start + 1e-6:
		var vis_val := _sample_vis(vis_keys, t_src_start) >= 0.5
		anim.track_insert_key(vtid, time_offset, vis_val)
		return

	# Gather all candidate times in [t_src_start, t_src_end]: endpoints, key times, and 0.5 crossings.
	var samples := PackedFloat32Array([t_src_start])
	var count := vis_keys.size() / 4
	for i in count:
		var k := i * 4
		var kt := vis_keys[k]
		if kt > t_src_start + 1e-5 and kt < t_src_end - 1e-5:
			samples.append(kt)
		if i + 1 < count:
			var inv_dt := vis_keys[k + 1]
			var v0 := vis_keys[k + 2]
			var v1 := vis_keys[k + 3]
			if inv_dt > 0.0 and ((v0 < 0.5 and v1 >= 0.5) or (v0 >= 0.5 and v1 < 0.5)):
				var t_cross := kt + ((0.5 - v0) / (v1 - v0)) / inv_dt
				if t_cross > t_src_start + 1e-5 and t_cross < t_src_end - 1e-5:
					samples.append(t_cross)
	samples.append(t_src_end)
	samples.sort()

	# Walk in playback order and emit the first key plus any visibility transitions.
	var n := samples.size()
	var prev_vis := false
	var have_prev := false
	for idx in n:
		var ts := samples[n - 1 - idx] if reverse else samples[idx]
		var ta := time_offset + _src_to_anim_time(ts, tr_fps, start_frame, play_fps, clip_dur, reverse)
		var probe_t := ts
		if idx < n - 1:
			var next_ts := samples[n - 2 - idx] if reverse else samples[idx + 1]
			if absf(next_ts - ts) > 1e-5:
				probe_t = ts + (next_ts - ts) * 0.01
		var cur_vis := _sample_vis(vis_keys, probe_t) >= 0.5
		if not have_prev or cur_vis != prev_vis:
			anim.track_insert_key(vtid, ta, cur_vis)
			prev_vis = cur_vis
			have_prev = true


static func _track_active_flags(tr: Dictionary) -> Dictionary:
	return {
		"pos": not _pos_track_is_identity(tr["pos"] as PackedFloat32Array),
		"rot": not _rot_track_is_identity(tr["rot"] as PackedFloat32Array),
		"scale": not _scale_track_is_identity(tr["scale"] as PackedFloat32Array),
		"vis": not (tr["vis"] as PackedFloat32Array).is_empty(),
	}


static func build(root: Node3D, meshes: Array[Dictionary], built: Array[Node3D],
		skel: Skeleton3D, unique_bone_names: PackedStringArray,
		bone_track_map: Dictionary) -> void:
	var clip_rows := MeshDecoder.decoded_clips(meshes)

	# Gather active non-skinned mesh tracks (mesh index -> {track, flags, node_path, vis_path}).
	var mesh_tracks: Dictionary = {}
	var any_tracks := not bone_track_map.is_empty()
	var bone_flags: Dictionary = {}
	for bi_var in bone_track_map:
		var bi := int(bi_var)
		var f := _track_active_flags(bone_track_map[bi] as Dictionary)
		bone_flags[bi] = f

	var root_skel_path := String(root.get_path_to(skel)) if skel != null else ""
	for i in meshes.size():
		if skel != null and not (meshes[i]["skeleton"] as Dictionary).is_empty():
			continue
		var tr := _pick_mesh_track(meshes[i])
		if tr.is_empty():
			continue
		var f := _track_active_flags(tr)
		if not (bool(f["pos"]) or bool(f["rot"]) or bool(f["scale"]) or bool(f["vis"])):
			continue
		var rel_path := String(root.get_path_to(built[i]))
		mesh_tracks[i] = {
			"track": tr,
			"flags": f,
			"path": NodePath(rel_path),
			"vis_path": NodePath(rel_path + ":visible"),
		}
		any_tracks = true

	if not any_tracks:
		return

	# Organize type-1 clips by owner mesh index; synthesize a default "Idle" clip for track-only files (Wind-a/b).
	var clips_by_mesh: Dictionary = {}
	for row in clip_rows:
		var mi := int(row["mesh"])
		var cs: Array = row["clips"]
		if not cs.is_empty():
			if not clips_by_mesh.has(mi):
				clips_by_mesh[mi] = []
			(clips_by_mesh[mi] as Array).append_array(cs)

	if clips_by_mesh.is_empty():
		var max_dur := 0.0
		var synth_fps := 30.0
		for i_var in mesh_tracks:
			var tr: Dictionary = (mesh_tracks[i_var] as Dictionary)["track"]
			max_dur = maxf(max_dur, float(tr["duration"]))
			synth_fps = float(tr["fps"])
		for bi_var in bone_track_map:
			var tr: Dictionary = bone_track_map[bi_var]
			max_dur = maxf(max_dur, float(tr["duration"]))
			synth_fps = float(tr["fps"])
		if max_dur <= 0.0:
			return
		var nframes := maxi(1, roundi(max_dur * synth_fps))
		clips_by_mesh[0] = [{
			"name": "Idle",
			"mode": 1,
			"duration": max_dur,
			"segments": [{
				"type": 1,
				"mode": 1,
				"start_frame": 0,
				"frames": nframes,
				"fps": synth_fps,
				"duration": max_dur,
			}],
		}]

	# Collect unique clip names in order of appearance, merging clips with the same name
	# across child meshes (e.g. two fan blades each owning an "Idle" clip).
	var clip_order: PackedStringArray = []
	var clip_entries: Dictionary = {}  # clip_name -> Array[{owner_mesh, clip, seg}]
	for mi_var in clips_by_mesh:
		var mi := int(mi_var)
		for clip_var in clips_by_mesh[mi] as Array:
			var clip: Dictionary = clip_var
			var seg := _first_type1_segment(clip)
			if seg.is_empty():
				continue
			var cname := String(clip["name"])
			if cname.is_empty():
				cname = "Clip_%d" % clip_order.size()
			if not clip_entries.has(cname):
				clip_order.append(cname)
				clip_entries[cname] = []
			(clip_entries[cname] as Array).append({
				"owner": mi,
				"clip": clip,
				"seg": seg,
			})

	if clip_order.is_empty():
		return

	var lib := AnimationLibrary.new()
	var loop_map: Dictionary = {}
	var bones: Array = (meshes[0]["skeleton"] as Dictionary).get("bones", []) if skel != null else []

	for cname in clip_order:
		var entries: Array = clip_entries[cname]
		var anim := Animation.new()
		var max_len := 0.0
		var chosen_mode := int((entries[0] as Dictionary)["clip"]["mode"])
		var per_mesh_owner: Dictionary = {}
		var root_entry: Dictionary = {}

		for e_var in entries:
			var e: Dictionary = e_var
			var seg: Dictionary = e["seg"]
			var play_fps := float(seg["fps"])
			var frames := int(seg["frames"])
			var dur := float(frames) / play_fps if play_fps > 0.0 else float(e["clip"]["duration"])
			dur = maxf(dur, 0.001)
			max_len = maxf(max_len, dur)
			var owner := int(e["owner"])
			if owner == 0:
				root_entry = e
			else:
				per_mesh_owner[owner] = e

		anim.length = max_len
		anim.loop_mode = _clip_loop_mode(chosen_mode)

		# Skeletal bone tracks (driven by mesh 0's clip).
		if skel != null and not root_entry.is_empty():
			var seg: Dictionary = root_entry["seg"]
			var mode := int(root_entry["clip"]["mode"])
			var start_frame := int(seg["start_frame"])
			var frames := int(seg["frames"])
			var play_fps := float(seg["fps"])
			var dur := float(frames) / play_fps if play_fps > 0.0 else max_len
			dur = maxf(dur, 0.001)
			var rev := (mode == 4)
			for bi_var in bone_track_map:
				var bi := int(bi_var)
				var bpath := NodePath("%s:%s" % [root_skel_path, unique_bone_names[bi]])
				var rest_mat: PackedFloat32Array = (bones[bi] as Dictionary)["matrix"]
				_add_transform_tracks(anim, bpath, rest_mat, bone_track_map[bi] as Dictionary,
						start_frame, frames, play_fps, dur, rev, 0.0, false, NodePath(),
						bone_flags[bi] as Dictionary)

		# Non-skinned mesh tracks (each driven by its own clip if present, else mesh 0's clip).
		for mi_var in mesh_tracks:
			var mi := int(mi_var)
			var entry: Dictionary = per_mesh_owner[mi] if per_mesh_owner.has(mi) else root_entry
			if entry.is_empty():
				continue
			var seg: Dictionary = entry["seg"]
			var mode := int(entry["clip"]["mode"])
			var start_frame := int(seg["start_frame"])
			var frames := int(seg["frames"])
			var play_fps := float(seg["fps"])
			var dur := float(frames) / play_fps if play_fps > 0.0 else max_len
			dur = maxf(dur, 0.001)
			var rev := (mode == 4)
			var info: Dictionary = mesh_tracks[mi]
			var rest_mat: PackedFloat32Array = meshes[mi]["local"]
			_add_transform_tracks(anim, info["path"] as NodePath, rest_mat, info["track"] as Dictionary,
					start_frame, frames, play_fps, dur, rev, 0.0, true, info["vis_path"] as NodePath,
					info["flags"] as Dictionary)

		if anim.get_track_count() > 0:
			lib.add_animation(cname, anim)
			loop_map[cname] = int(anim.loop_mode)

	if lib.get_animation_list().is_empty():
		return

	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	ap.add_animation_library("", lib)
	root.add_child(ap)
	ap.root_node = NodePath("..")
	root.set_meta("extras", {_CLIP_LOOPS_KEY: loop_map})


static func restore(scene: Node3D) -> void:
	var ap := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		return
	var loop_map: Dictionary = {}
	if scene.has_meta("extras"):
		var extras: Variant = scene.get_meta("extras")
		if extras is Dictionary and (extras as Dictionary).has(_CLIP_LOOPS_KEY):
			var lm: Variant = (extras as Dictionary)[_CLIP_LOOPS_KEY]
			if lm is Dictionary:
				loop_map = lm as Dictionary

	var anim_root: Node = ap.get_node_or_null(ap.root_node)
	if anim_root == null:
		anim_root = scene
	var skel := anim_root.find_child("Skeleton3D", true, false) as Skeleton3D
	var skel_rel := String(anim_root.get_path_to(skel)) if skel != null else ""

	for aname in ap.get_animation_list():
		var anim := ap.get_animation(aname)
		if anim == null:
			continue
		if loop_map.has(aname):
			anim.loop_mode = int(loop_map[aname]) as Animation.LoopMode
		if skel == null:
			continue
		# Godot's glTF KHR_animation_pointer importer writes bone-attached node paths via the glTF
		# joint hierarchy (e.g. "Scene Root/Bip01/JOINT_TRAY:visible") rather than through Skeleton3D.
		for ti in anim.get_track_count():
			if anim.track_get_type(ti) != Animation.TYPE_VALUE:
				continue
			var tpath := anim.track_get_path(ti)
			var node_part := String(tpath.get_concatenated_names())
			if node_part.is_empty() or anim_root.get_node_or_null(NodePath(node_part)) != null:
				continue
			var nparts := tpath.get_name_count()
			var sub := String(tpath.get_concatenated_subnames())
			for k in nparts:
				var tail := PackedStringArray()
				for j in range(k, nparts):
					tail.append(String(tpath.get_name(j)))
				var cand := "%s/%s" % [skel_rel, "/".join(tail)]
				if anim_root.get_node_or_null(NodePath(cand)) != null:
					var fixed := cand if sub.is_empty() else "%s:%s" % [cand, sub]
					anim.track_set_path(ti, NodePath(fixed))
					break
	_restore_rest_tracks(ap, anim_root)


## Godot's glTF loader drops a clip's transform track when all its keys equal the node's rest, so
## that bone would keep the previous clip's pose (a teacher walked folded over after his Idle).
## Gives every clip a rest key for each transform track another clip of the model has.
static func _restore_rest_tracks(ap: AnimationPlayer, anim_root: Node) -> void:
	var used: Dictionary = {}  # [NodePath, track type] -> true
	for aname in ap.get_animation_list():
		var anim := ap.get_animation(aname)
		for ti in anim.get_track_count():
			var ty := anim.track_get_type(ti)
			if ty == Animation.TYPE_POSITION_3D or ty == Animation.TYPE_ROTATION_3D or ty == Animation.TYPE_SCALE_3D:
				used[[anim.track_get_path(ti), ty]] = true
	for aname in ap.get_animation_list():
		var anim := ap.get_animation(aname)
		for key: Array in used:
			var path := key[0] as NodePath
			var ty := int(key[1])
			if anim.find_track(path, ty) >= 0:
				continue
			var node := anim_root.get_node_or_null(NodePath(path.get_concatenated_names()))
			var rest := Transform3D.IDENTITY
			if node is Skeleton3D and path.get_subname_count() > 0:
				var bone := (node as Skeleton3D).find_bone(String(path.get_subname(0)))
				if bone < 0:
					continue
				rest = (node as Skeleton3D).get_bone_rest(bone)
			elif node is Node3D:
				rest = (node as Node3D).transform
			else:
				continue
			var ti := anim.add_track(ty)
			anim.track_set_path(ti, path)
			if ty == Animation.TYPE_POSITION_3D:
				anim.position_track_insert_key(ti, 0.0, rest.origin)
			elif ty == Animation.TYPE_ROTATION_3D:
				anim.rotation_track_insert_key(ti, 0.0, rest.basis.get_rotation_quaternion())
			else:
				anim.scale_track_insert_key(ti, 0.0, rest.basis.get_scale())
