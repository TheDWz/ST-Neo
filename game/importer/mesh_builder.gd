# gdlint: disable=max-file-lines
class_name MeshBuilder
## Builds a Godot Node3D hierarchy of MeshInstance3D nodes, Skeleton3D/Skin rigs, and
## AnimationPlayer clips from decoded MeshDecoder data, and exports/loads scenes via GLTFDocument.


const _TO_GODOT_BASIS := Basis(
	Vector3(1.0, 0.0, 0.0),
	Vector3(0.0, 0.0, -1.0),
	Vector3(0.0, 1.0, 0.0),
)
const _FROM_GODOT_BASIS := Basis(
	Vector3(1.0, 0.0, 0.0),
	Vector3(0.0, 0.0, 1.0),
	Vector3(0.0, -1.0, 0.0),
)


const BLEND_PREFIX := "st_blend_"
## A material lit by lightmap page N is named st_lm_N_ (the exporter may append digits to repeated names): glTF keeps
## UV2 but not the lightmap, which load_glb puts back from the <mesh>_ltmap.mob folder beside the .glb.
const LM_PREFIX := "st_lm_"
const _CLIP_LOOPS_KEY := "st_clip_loops"


static func _to_godot(v: Vector3) -> Vector3:
	return Vector3(v.x, v.z, -v.y)


static func _quat_to_godot(qx: float, qy: float, qz: float, qw: float) -> Quaternion:
	return Quaternion(qx, qz, -qy, qw).normalized()


## Converts a file-space 3x4 row-vector affine matrix (Z-up) to a Godot Transform3D (Y-up).
static func local_to_transform(local: PackedFloat32Array) -> Transform3D:
	var r_t := Basis(
		Vector3(local[0], local[1], local[2]),
		Vector3(local[3], local[4], local[5]),
		Vector3(local[6], local[7], local[8]),
	)
	var t := Vector3(local[9], local[10], local[11])
	return Transform3D(_TO_GODOT_BASIS * r_t * _FROM_GODOT_BASIS, _TO_GODOT_BASIS * t)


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


static func _texture_has_alpha(tex: Texture2D, cache: Dictionary) -> bool:
	var id := tex.get_instance_id()
	if cache.has(id):
		return cache[id]
	var img := tex.get_image()
	var has_alpha := false
	if img != null:
		if img.is_compressed():
			var copy := img.duplicate() as Image
			if copy != null and copy.decompress() == OK:
				has_alpha = copy.detect_alpha() != Image.ALPHA_NONE
		else:
			has_alpha = img.detect_alpha() != Image.ALPHA_NONE
	cache[id] = has_alpha
	return has_alpha


static func _make_material(mat_id: int, lm_page: int, textures: Array[Texture2D],
		lightmaps: Array[Texture2D], alpha_cache: Dictionary) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if mat_id >= 0 and mat_id < textures.size() and textures[mat_id] != null:
		var tex := textures[mat_id]
		mat.albedo_texture = tex
		var blend: String = tex.get_meta("blend", "")
		if not blend.is_empty():  # a layer drawn over what is below it: texture only, no lighting
			mat.vertex_color_use_as_albedo = false
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_MUL if blend == "mul" else BaseMaterial3D.BLEND_MODE_ADD
			mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			# glTF has no mul/add blend: load_glb restores it by name (the exporter may append digits)
			mat.resource_name = BLEND_PREFIX + blend
			return mat
		if _texture_has_alpha(tex, alpha_cache):
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			mat.alpha_scissor_threshold = 0.5
	if lm_page >= 0 and lm_page < lightmaps.size() and lightmaps[lm_page] != null:
		mat.detail_enabled = true
		mat.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
		mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		mat.detail_albedo = lightmaps[lm_page]
		mat.resource_name = LM_PREFIX + str(lm_page) + "_"
	return mat


static func _build_array_mesh(m: Dictionary, textures: Array[Texture2D],
		lightmaps: Array[Texture2D], mat_cache: Dictionary, alpha_cache: Dictionary,
		skin_data: Dictionary = {}, for_import := false) -> Mesh:
	var ntri: int = m["ntri"]
	var indices: PackedInt32Array = m["indices"]
	var positions: PackedVector3Array = m["positions"]
	var materials: PackedInt32Array = m["materials"]
	var corner_uv: PackedInt32Array = m["corner_uv"]
	var corner_smooth: PackedInt32Array = m["corner_smooth"]
	var corner_color: PackedColorArray = m["corner_color"]
	var uvs: PackedVector2Array = m["uvs"]
	var face_normals: PackedVector3Array = m["face_normals"]
	var smooth: PackedInt32Array = m["smooth"]
	var corner_refs: PackedInt32Array = m["corner_refs"]
	var lm_list: Array = m["lightmaps"]

	var has_skin := not skin_data.is_empty()
	var skin_offsets := PackedInt32Array()
	var inf_bones := PackedInt32Array()
	var inf_weights := PackedFloat32Array()
	var skin_slots := 4
	var surface_flags := 0
	if has_skin:
		skin_offsets = skin_data["offsets"]
		inf_bones = skin_data["inf_bones"]
		inf_weights = skin_data["inf_weights"]
		if int(skin_data["max_influences"]) > 4:
			skin_slots = 8
			surface_flags = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS

	var has_lm := false
	var lm_uvs := PackedVector2Array()
	var lm_pages := PackedInt32Array()
	var lm_corner_uv := PackedInt32Array()
	if not lm_list.is_empty():
		var lm0: Dictionary = lm_list[0]
		var pages: PackedInt32Array = lm0["pages"]
		if pages.size() == ntri:
			has_lm = true
			lm_uvs = lm0["uvs"]
			lm_pages = pages
			lm_corner_uv = lm0["corner_uv"]

	# Frame 0 per-triangle face normals in file coordinates.
	var tri_normals := PackedVector3Array()
	tri_normals.resize(ntri)
	if face_normals.size() >= ntri:
		for t in ntri:
			tri_normals[t] = face_normals[t]
	else:
		for t in ntri:
			var ci := t * 3
			var a := positions[indices[ci]]
			var b := positions[indices[ci + 1]]
			var c := positions[indices[ci + 2]]
			tri_normals[t] = (c - a).cross(b - a).normalized()

	var has_smooth := not smooth.is_empty()
	var smooth_normals := PackedVector3Array()
	var tri_normals_godot := PackedVector3Array()
	if has_smooth:
		var nsmooth := smooth.size() / 3
		smooth_normals.resize(nsmooth)
		for s in nsmooth:
			var first := smooth[s * 3 + 1]
			var end := smooth[s * 3 + 2]
			var acc := Vector3.ZERO
			for r in range(first, end):
				var tri_idx := corner_refs[r] >> 2
				acc += tri_normals[tri_idx]
			smooth_normals[s] = _to_godot(acc.normalized())
	else:
		tri_normals_godot.resize(ntri)
		for t in ntri:
			tri_normals_godot[t] = _to_godot(tri_normals[t])

	# Group triangles by (material, lightmap page).
	var groups := {}
	for t in ntri:
		var key := Vector2i(materials[t], lm_pages[t] if has_lm else -1)
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(t)

	# For the import a CpuMesh: an ArrayMesh lives in the RenderingServer and is read back from it on export.
	var array_mesh: Mesh = CpuMesh.new() if for_import else ArrayMesh.new()
	var has_uvs := not uvs.is_empty()

	for key: Vector2i in groups:
		var tris: Array = groups[key]
		var lit := key.y >= 0 and key.y < lightmaps.size() and lightmaps[key.y] != null
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var uv1s := PackedVector2Array()
		var colors := PackedColorArray()
		var uv2s := PackedVector2Array()
		var surf_bones := PackedInt32Array()
		var surf_weights := PackedFloat32Array()
		var surf_indices := PackedInt32Array()
		surf_indices.resize(tris.size() * 3)
		var vert_map := {}
		var out_i := 0

		for t: int in tris:
			var base_ci := t * 3
			for c in 3:
				var ci := base_ci + c
				var v_idx := indices[ci]
				var uv_idx := corner_uv[ci]
				var sm_idx := corner_smooth[ci] if has_smooth else t
				# Lightmapped faces ignore the vertex colour: some meshes store near-black colours there
				# (Art_Small_Exterior: every corner). glTF always multiplies COLOR_0, so write white.
				var col := Color.WHITE if lit else corner_color[ci]
				var lm_uv_idx := lm_corner_uv[ci] if has_lm else -1
				var vkey := "%d:%d:%d:%d:%d" % [v_idx, uv_idx, sm_idx, col.to_rgba32(), lm_uv_idx]
				var local_idx: int
				if vert_map.has(vkey):
					local_idx = vert_map[vkey]
				else:
					local_idx = verts.size()
					vert_map[vkey] = local_idx
					verts.append(_to_godot(positions[v_idx]))
					norms.append(smooth_normals[sm_idx] if has_smooth else tri_normals_godot[t])
					uv1s.append(uvs[uv_idx] if has_uvs else Vector2.ZERO)
					colors.append(col)
					if has_lm:
						uv2s.append(lm_uvs[lm_uv_idx])
					if has_skin:
						_append_vertex_skin(v_idx, skin_offsets, inf_bones, inf_weights, skin_slots,
								surf_bones, surf_weights)
				surf_indices[out_i] = local_idx
				out_i += 1

		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_TEX_UV] = uv1s
		arrays[Mesh.ARRAY_COLOR] = colors
		if has_lm:
			arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		if has_skin:
			arrays[Mesh.ARRAY_BONES] = surf_bones
			arrays[Mesh.ARRAY_WEIGHTS] = surf_weights
		arrays[Mesh.ARRAY_INDEX] = surf_indices
		if not mat_cache.has(key):
			mat_cache[key] = _make_material(key.x, key.y, textures, lightmaps, alpha_cache)
		if for_import:
			(array_mesh as CpuMesh).add_surface(arrays, mat_cache[key], surface_flags)
		else:
			(array_mesh as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, surface_flags)
			array_mesh.surface_set_material(array_mesh.get_surface_count() - 1, mat_cache[key])

	return array_mesh


static func _append_vertex_skin(v_idx: int, offsets: PackedInt32Array, inf_bones: PackedInt32Array,
		inf_weights: PackedFloat32Array, slots: int, out_bones: PackedInt32Array,
		out_weights: PackedFloat32Array) -> void:
	var s := offsets[v_idx]
	var e := offsets[v_idx + 1]
	var cnt := e - s
	if cnt <= slots:
		for k in range(s, e):
			out_bones.append(inf_bones[k])
			out_weights.append(inf_weights[k])
		for _pad in range(cnt, slots):
			out_bones.append(0)
			out_weights.append(0.0)
		return
	var pairs: Array[Array] = []
	pairs.resize(cnt)
	for i in cnt:
		pairs[i] = [inf_weights[s + i], inf_bones[s + i]]
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	var wsum := 0.0
	for i in slots:
		wsum += float(pairs[i][0])
	var inv := 1.0 / wsum if wsum > 0.0 else 0.0
	for i in slots:
		out_bones.append(int(pairs[i][1]))
		out_weights.append(float(pairs[i][0]) * inv)


static func _slot_bone_name(parent_mesh: Dictionary, slot: int) -> String:
	var nodes: Array = parent_mesh["nodes"]
	if slot < 0 or slot >= nodes.size():
		return ""
	var snode: Dictionary = nodes[slot]
	if int(snode.get("id", -1)) != 0:
		return ""
	var blob: PackedByteArray = snode["data"]
	if blob.size() != 64:
		return ""
	var nul := -1
	for j in 64:
		if blob[j] == 0:
			nul = j
			break
	var end := nul if nul >= 0 else 64
	if end == 0:
		return ""
	return blob.slice(0, end).get_string_from_ascii()


static func _match_tracks_to_bones(bones: Array[Dictionary], tracks: Array[Dictionary]) -> Dictionary:
	var by_name: Dictionary = {}
	for bi in bones.size():
		var nm := String(bones[bi]["name"])
		if not by_name.has(nm):
			by_name[nm] = []
		(by_name[nm] as Array).append(bi)
	var seen: Dictionary = {}
	var mapping: Dictionary = {}
	for tr in tracks:
		var nm := String(tr["name"])
		if not by_name.has(nm):
			continue
		var idx_list: Array = by_name[nm]
		var occ := int(seen.get(nm, 0))
		if occ < idx_list.size():
			mapping[int(idx_list[occ])] = tr
			seen[nm] = occ + 1
	return mapping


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
	var rest_xf := local_to_transform(rest_mat)
	var rest_q := rest_xf.basis.orthonormalized().get_rotation_quaternion()

	if has_pos:
		var tid := anim.find_track(target_path, Animation.TYPE_POSITION_3D)
		if tid == -1:
			tid = anim.add_track(Animation.TYPE_POSITION_3D)
			anim.track_set_path(tid, target_path)
		if frames <= 1 or t_src_end <= t_src_start + 1e-6:
			var p := rest_xf.origin + rest_xf.basis * _to_godot(_sample_pos(pos_keys, t_src_start))
			anim.position_track_insert_key(tid, time_offset, p)
			anim.position_track_insert_key(tid, time_offset + clip_dur, p)
		else:
			var times := _collect_times_in_range(pos_keys, 5, t_src_start, t_src_end)
			var n := times.size()
			for idx in n:
				var ts := times[n - 1 - idx] if reverse else times[idx]
				var ta := time_offset + _src_to_anim_time(ts, tr_fps, start_frame, play_fps, clip_dur, reverse)
				var p := rest_xf.origin + rest_xf.basis * _to_godot(_sample_pos(pos_keys, ts))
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
			var xf := local_to_transform(m_local)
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


static func _build_animations(root: Node3D, meshes: Array[Dictionary], built: Array[Node3D],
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


## Builds a nested Node3D hierarchy from decoded meshes, including Skeleton3D/Skin rigs and
## AnimationPlayer clips when present.
static func build(meshes: Array[Dictionary], textures: Array[Texture2D],
		lightmaps: Array[Texture2D], for_import := false) -> Node3D:
	var root := Node3D.new()
	var built: Array[Node3D] = []
	built.resize(meshes.size())
	var used_names := {}
	var mat_cache := {}
	var alpha_cache := {}

	var root_skel_dict: Dictionary = meshes[0].get("skeleton", {}) if not meshes.is_empty() else {}
	var has_root_skel := not root_skel_dict.is_empty()
	var skel: Skeleton3D = null
	var skin: Skin = null
	var unique_bone_names := PackedStringArray()
	var bone_name_to_idx: Dictionary = {}
	var bone_attachments: Dictionary = {}
	var bone_track_map: Dictionary = {}

	if has_root_skel:
		skel = Skeleton3D.new()
		skel.name = "Skeleton3D"
		root.add_child(skel)
		var bones: Array[Dictionary] = root_skel_dict["bones"]
		unique_bone_names.resize(bones.size())
		var seen_bones: Dictionary = {}
		for bi in bones.size():
			var b: Dictionary = bones[bi]
			var raw_bname := String(b["name"])
			var occ := int(seen_bones.get(raw_bname, 0))
			seen_bones[raw_bname] = occ + 1
			var ubname := raw_bname if occ == 0 else "%s_%d" % [raw_bname, occ]
			unique_bone_names[bi] = ubname
			if not bone_name_to_idx.has(raw_bname):
				bone_name_to_idx[raw_bname] = bi
			skel.add_bone(ubname)
			skel.set_bone_rest(bi, local_to_transform(b["matrix"] as PackedFloat32Array))
		for bi in bones.size():
			var p := int(bones[bi]["parent"])
			if p >= 0:
				skel.set_bone_parent(bi, p)
		skel.reset_bone_poses()

		skin = Skin.new()
		for bi in bones.size():
			skin.add_bind(bi, skel.get_bone_global_rest(bi).affine_inverse())
		var root_tracks: Array[Dictionary] = meshes[0].get("tracks", [])
		bone_track_map = _match_tracks_to_bones(bones, root_tracks)

	for i in meshes.size():
		var m := meshes[i]
		var raw_name: String = m["name"]
		var comma := raw_name.find(",")
		var base_name := raw_name.substr(0, comma) if comma >= 0 else raw_name
		var node_name := base_name
		if used_names.has(node_name):
			node_name = "%s_%d" % [base_name, i]
		used_names[node_name] = true

		var m_skel: Dictionary = m.get("skeleton", {})
		var is_skinned := has_root_skel and not m_skel.is_empty()
		var node: Node3D
		if (m["ntri"] as int) > 0:
			var mi := MeshInstance3D.new()
			mi.mesh = _build_array_mesh(m, textures, lightmaps, mat_cache, alpha_cache,
					m_skel if is_skinned else {}, for_import)
			if is_skinned:
				mi.skin = skin
			node = mi
		else:
			node = Node3D.new()
		node.name = node_name
		built[i] = node

		if is_skinned:
			node.transform = Transform3D.IDENTITY
			skel.add_child(node)
			if node is MeshInstance3D:
				(node as MeshInstance3D).skeleton = NodePath("..")
		elif has_root_skel and int(m["parent"]) == 0:
			node.transform = local_to_transform(m["local"])
			var slot_bname := _slot_bone_name(meshes[0], int(m["slot"]))
			var root_bname := String((root_skel_dict["bones"][0] as Dictionary)["name"])
			if not slot_bname.is_empty() and slot_bname != root_bname and bone_name_to_idx.has(slot_bname):
				var attach_bi := int(bone_name_to_idx[slot_bname])
				var ubname := unique_bone_names[attach_bi]
				var ba: BoneAttachment3D
				if bone_attachments.has(attach_bi):
					ba = bone_attachments[attach_bi] as BoneAttachment3D
				else:
					ba = BoneAttachment3D.new()
					ba.name = ubname
					ba.bone_name = ubname
					skel.add_child(ba)
					bone_attachments[attach_bi] = ba
				ba.add_child(node)
			else:
				root.add_child(node)
		else:
			node.transform = local_to_transform(m["local"])
			var parent_idx: int = m["parent"]
			var parent_node: Node3D = root if parent_idx < 0 else built[parent_idx]
			parent_node.add_child(node)

	_build_animations(root, meshes, built, skel, unique_bone_names, bone_track_map)
	return root


static func _restore_animations(scene: Node3D) -> void:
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


## Loads a .glb written by save_glb, restoring what glTF cannot store. Null on failure.
static func load_glb(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		return null
	var scene := doc.generate_scene(state) as Node3D
	if scene == null:
		return null
	var mipmapped := {}
	var lightmaps := {}
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var mat := mesh.surface_get_material(s) as BaseMaterial3D
			if mat == null:
				continue
			mat.albedo_texture = _with_mipmaps(mat.albedo_texture, mipmapped)
			if mat.resource_name.begins_with(LM_PREFIX):
				var page := _lightmap_page(path, mat.resource_name.trim_prefix(LM_PREFIX).get_slice("_", 0).to_int(), lightmaps)
				if page != null:
					mat.detail_enabled = true
					mat.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
					mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
					mat.detail_albedo = page
				continue
			if not mat.resource_name.begins_with(BLEND_PREFIX):
				continue
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_MUL if mat.resource_name.trim_prefix(BLEND_PREFIX).begins_with("mul") \
					else BaseMaterial3D.BLEND_MODE_ADD
			mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.vertex_color_use_as_albedo = false
	_hide_lods(scene)
	_restore_animations(scene)
	return scene


# Models carry lower-detail copies (LOD1..LOD9) in the same place as the full mesh. Drawn together they z-fought
# (hatched walls) and cast doubled, odd-shaped shadows; only the full-detail mesh shows.
static func _hide_lods(root: Node) -> void:
	for n in root.find_children("*", "Node3D", true, false):
		if RegEx.create_from_string("(?i)lod[1-9]").search(n.name) != null:
			(n as Node3D).visible = false


# Lightmap page `page` of the .glb at `glb_path` (<name>_ltmap.mob/<page>.png beside it), loaded once per model.
static func _lightmap_page(glb_path: String, page: int, cache: Dictionary) -> Texture2D:
	if not cache.has(page):
		var png := glb_path.get_basename() + "_ltmap.mob".path_join("%d.png" % page)
		var img := Image.load_from_file(png) if FileAccess.file_exists(png) else null
		cache[page] = ImageTexture.create_from_image(img) if img != null else null
	return cache[page]


# glTF loads its images without mipmaps, and the materials sample with them: shrunk on screen, fine texture detail
# (the portables' siding) aliased into diagonal hatching. `done` maps each texture to its mipmapped copy.
static func _with_mipmaps(tex: Texture2D, done: Dictionary) -> Texture2D:
	if tex == null:
		return null
	if not done.has(tex):
		var img := tex.get_image()
		if img == null or img.has_mipmaps() or img.is_compressed():
			done[tex] = tex
		else:
			img.generate_mipmaps()
			done[tex] = ImageTexture.create_from_image(img)
	return done[tex]


## Exports a Node3D scene to a .glb file using GLTFDocument.
static func save_glb(root: Node3D, path: String) -> Error:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	if err != OK:
		return err
	return doc.write_to_filesystem(state, path)
