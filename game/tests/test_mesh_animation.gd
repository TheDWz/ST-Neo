extends TestCase
## Unit tests for .mesh skeleton/track/clip decoding, MeshBuilder animation glTF round-trip,
## viewer clip picker, World tree posing, and ST_DATA verification.

const _VIEWER_SCENE_PATH := "res://scenes/viewer/viewer.tscn"
const _WORLD_VIEW_SCENE_PATH := "res://scenes/world/world_view.tscn"


static func _fixed_str(text: String, size: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(size)
	var ascii := text.to_ascii_buffer()
	for i in mini(ascii.size(), size - 1):
		out[i] = ascii[i]
	return out


static func _u32(v: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(4)
	b.encode_u32(0, v)
	return b


static func _f32s(vals: Array[float]) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(vals.size() * 4)
	for i in vals.size():
		b.encode_float(i * 4, vals[i])
	return b


static func _make_clip_blob(recs: Array[Dictionary], flag: int = 1) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(4)
	out.encode_u16(0, recs.size())
	out.encode_u16(2, flag)
	for r in recs:
		var rec := _fixed_str(String(r.get("name", "")), 64)
		var tail := PackedByteArray()
		tail.resize(36)
		tail.encode_u32(0, int(r.get("u0", 0)))
		tail.encode_u32(4, int(r.get("type", 4)))
		tail.encode_u32(8, int(r.get("mode", 0)))
		tail.encode_u32(12, int(r.get("start_frame", 0)))
		tail.encode_u32(16, int(r.get("frames", 0)))
		var fps := float(r.get("fps", 30.0))
		var dur := float(r.get("duration", 0.0))
		tail.encode_float(20, fps)
		tail.encode_float(24, dur)
		tail.encode_float(28, 1.0 / dur if dur > 0.0 else 0.0)
		tail.encode_u32(32, int(r.get("arg", 0)))
		rec.append_array(tail)
		out.append_array(rec)
	return out


static func _make_base_mesh_bytes(flags: int, nodes: Array[Dictionary],
		tracks_bytes: PackedByteArray, skel_bytes: PackedByteArray) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(0xF0)
	b.encode_u32(0x00, 53)
	b.encode_u32(0x04, 1)  # ntri
	b.encode_u32(0x08, 3)  # nvert
	b.encode_u32(0x4C, flags | 0x20000)
	var name_bytes := "Scene Root".to_ascii_buffer()
	for i in name_bytes.size():
		b[0x50 + i] = name_bytes[i]
	b.encode_u32(0x74, 1)  # nuv
	b.encode_u32(0x94, nodes.size())
	b.encode_u32(0xC4, 1)  # frames

	# Indices (6 B)
	var idx := PackedByteArray()
	idx.resize(6)
	idx.encode_u16(0, 0)
	idx.encode_u16(2, 1)
	idx.encode_u16(4, 2)
	b.append_array(idx)

	# Positions (36 B, Z-up): (0,0,0), (0,1,0), (1,0,1)
	b.append_array(_f32s([0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 1.0, 0.0, 1.0]))

	# Triangle (40 B)
	var tri := PackedByteArray()
	tri.resize(40)
	tri.encode_u32(0, 0xFFFFFFFF)
	tri.encode_u32(12, 0xFFFFFFFF)
	tri.encode_u32(24, 0xFFFFFFFF)
	tri.encode_u32(36, 0xFFFFFFFF)
	b.append_array(tri)

	# UV (8 B)
	b.append_array(_f32s([0.0, 0.0]))

	# Scene nodes
	for node in nodes:
		var mat: PackedFloat32Array = node["matrix"]
		b.append_array(mat.to_byte_array())
		var hdr := PackedByteArray()
		hdr.resize(8)
		hdr.encode_u32(0, int(node["id"]))
		var data: PackedByteArray = node["data"]
		hdr.encode_u32(4, data.size())
		b.append_array(hdr)
		b.append_array(data)
	if not nodes.is_empty():
		var anim_flags := PackedByteArray()
		anim_flags.resize(nodes.size() * 4)
		b.append_array(anim_flags)

	# Library (64 B)
	b.append_array(_fixed_str("t_materials.mob", 64))

	if (flags & 0x8000) != 0:
		b.append_array(tracks_bytes)
	if (flags & 0x10000) != 0:
		b.append_array(skel_bytes)
	return b


static func _make_track_section(track_name: String, dur: float, fps: float,
		pos_keys: Array[Array], rot_keys: Array[Array],
		scale_keys: Array[Array], vis_keys: Array[Array]) -> PackedByteArray:
	var out := PackedByteArray()
	out.append_array(_u32(1))
	out.append_array(_u32(1))
	out.append_array(_fixed_str(track_name, 64))
	out.append_array(_f32s([dur, fps, 1.0 / fps]))

	out.append_array(_u32(pos_keys.size()))
	for k in pos_keys:
		out.append_array(_f32s([float(k[0]), float(k[1]), float(k[2]), float(k[3]), float(k[4])]))

	out.append_array(_u32(rot_keys.size()))
	for k in rot_keys:
		out.append_array(_f32s([float(k[0]), float(k[1]), float(k[2]), float(k[3]), float(k[4]), float(k[5])]))

	out.append_array(_u32(scale_keys.size()))
	for k in scale_keys:
		var arr: Array[float] = []
		for v in k:
			arr.append(float(v))
		out.append_array(_f32s(arr))

	out.append_array(_u32(vis_keys.size()))
	for k in vis_keys:
		out.append_array(_f32s([float(k[0]), float(k[1]), float(k[2]), float(k[3])]))
	return out


static func _make_skeleton_section() -> PackedByteArray:
	var out := PackedByteArray()
	# Tagged v2 layout: tag 100, 2 bones, max_inf=2, nvert=3, ninf=4
	out.append_array(_u32(100))
	out.append_array(_u32(2))
	out.append_array(_u32(2))
	out.append_array(_u32(3))
	out.append_array(_u32(4))

	# Bone 0: "Scene Root", parent -1, identity
	out.append_array(_f32s([1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0]))
	var p0 := PackedByteArray()
	p0.resize(4)
	p0.encode_s32(0, -1)
	out.append_array(p0)
	out.append_array(_fixed_str("Scene Root", 60))
	out.append_array(_u32(0))

	# Bone 1: "Bip01 L Thigh", parent 0, translate (0, 0, 1)
	out.append_array(_f32s([1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0]))
	var p1 := PackedByteArray()
	p1.resize(4)
	p1.encode_s32(0, 0)
	out.append_array(p1)
	out.append_array(_fixed_str("Bip01 L Thigh", 60))
	out.append_array(_u32(0))

	# CSR offsets (4 * u16): [0, 1, 3, 4]
	var offs := PackedByteArray()
	offs.resize(8)
	offs.encode_u16(0, 0)
	offs.encode_u16(2, 1)
	offs.encode_u16(4, 3)
	offs.encode_u16(6, 4)
	out.append_array(offs)

	# 4 * 32-byte influences: (u16 bone, u16 pad, 3f normal, 3f pos, f weight)
	var infs := [
		[0, Vector3(0, 0, 1), Vector3(0, 0, 0), 1.0],
		[0, Vector3(0, 0, 1), Vector3(0, 1, 0), 0.25],
		[1, Vector3(0, 0, 1), Vector3(0, 1, -1), 0.75],
		[1, Vector3(0, 0, 1), Vector3(1, 0, 0), 1.0],
	]
	for inf in infs:
		var rec := PackedByteArray()
		rec.resize(32)
		rec.encode_u16(0, int(inf[0]))
		rec.encode_u16(2, 0)
		var nrm: Vector3 = inf[1]
		var lp: Vector3 = inf[2]
		rec.encode_float(4, nrm.x)
		rec.encode_float(8, nrm.y)
		rec.encode_float(12, nrm.z)
		rec.encode_float(16, lp.x)
		rec.encode_float(20, lp.y)
		rec.encode_float(24, lp.z)
		rec.encode_float(28, float(inf[3]))
		out.append_array(rec)
	return out


## Walks a Skeleton3D bone's parent chain using local poses (works inside SceneTree._initialize()).
static func _bone_global_pose(skel: Skeleton3D, bone_idx: int) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur := bone_idx
	while cur >= 0:
		xf = skel.get_bone_pose(cur) * xf
		cur = skel.get_bone_parent(cur)
	return xf


static func _write_text(path: String, text: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true


func test_decode_tracks_synthetic() -> void:
	var half := sqrt(0.5)
	var tracks_sec := _make_track_section(
		"Joint_Trunk", 2.0, 30.0,
		[[0.0, 0.5, 0.0, 0.0, 0.0], [2.0, 0.0, 1.0, 2.0, 3.0]],
		[[0.0, 0.5, 0.0, 0.0, 0.0, 1.0], [2.0, 0.0, 0.0, 0.0, half, half]],
		[
			[0.0, 0.5, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
			[2.0, 0.0, 2.0, 0.0, 0.0, 0.0, 2.0, 0.0, 0.0, 0.0, 4.0],
		],
		[[0.0, 1.0, 0.0, 1.0], [1.0, 0.0, 1.0, 1.0]]
	)
	var bytes := _make_base_mesh_bytes(0x8000, [], tracks_sec, PackedByteArray())
	var meshes := MeshDecoder.parse_all(bytes)
	check_eq(meshes.size(), 1, "mesh with 0x8000 tracks parsed")
	if meshes.is_empty():
		return
	var tracks: Array = meshes[0]["tracks"]
	check_eq(tracks.size(), 1, "1 track decoded")
	if tracks.size() != 1:
		return
	var tr: Dictionary = tracks[0]
	check_eq(tr["name"], "Joint_Trunk", "track name")
	check(absf(float(tr["duration"]) - 2.0) < 1e-5, "track duration")
	check(absf(float(tr["fps"]) - 30.0) < 1e-5, "track fps")
	var pos: PackedFloat32Array = tr["pos"]
	var rot: PackedFloat32Array = tr["rot"]
	var sc: PackedFloat32Array = tr["scale"]
	var vis: PackedFloat32Array = tr["vis"]
	check_eq(pos.size(), 10, "2 pos keys (10 floats)")
	check(absf(pos[7] - 1.0) < 1e-5 and absf(pos[8] - 2.0) < 1e-5 and absf(pos[9] - 3.0) < 1e-5, "pos key[1] xyz")
	check_eq(rot.size(), 12, "2 rot keys (12 floats)")
	check(absf(rot[10] - half) < 1e-5 and absf(rot[11] - half) < 1e-5, "rot key[1] quat")
	check_eq(sc.size(), 22, "2 scale keys (22 floats)")
	check(absf(sc[13] - 2.0) < 1e-5 and absf(sc[21] - 4.0) < 1e-5, "scale key[1] diag")
	check_eq(vis.size(), 8, "2 vis keys (8 floats)")
	check(absf(vis[2] - 0.0) < 1e-5 and absf(vis[3] - 1.0) < 1e-5, "vis key[0] ramp 0->1")


func test_decode_tracks_rejects_bad_quat() -> void:
	expected_errors = 1
	var tracks_sec := _make_track_section(
		"Bad", 1.0, 30.0,
		[],
		[[0.0, 0.0, 2.0, 0.0, 0.0, 0.0]],
		[],
		[]
	)
	var bytes := _make_base_mesh_bytes(0x8000, [], tracks_sec, PackedByteArray())
	check(MeshDecoder.parse_all(bytes).is_empty(), "non-unit quaternion must fail")


func test_decode_skeleton_and_glb_round_trip_synthetic() -> void:
	var half := sqrt(0.5)
	var tracks_sec := _make_track_section(
		"Bip01 L Thigh", 1.0, 30.0,
		[[0.0, 1.0, 0.0, 0.0, 0.0], [1.0, 0.0, 0.0, 0.0, 0.5]],
		[[0.0, 1.0, 0.0, 0.0, 0.0, 1.0], [1.0, 0.0, half, 0.0, 0.0, half]],
		[],
		[]
	)
	var clip_blob := _make_clip_blob([
		{"name": "Walk", "type": 4, "mode": 1, "fps": 30.0, "duration": 1.0, "arg": 1},
		{"type": 1, "mode": 1, "start_frame": 0, "frames": 30, "fps": 30.0, "duration": 1.0},
	])
	var ident := PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0])
	var nodes: Array[Dictionary] = [{"id": 63, "matrix": ident, "data": clip_blob}]
	var skel_sec := _make_skeleton_section()
	var bytes := _make_base_mesh_bytes(0x8000 | 0x10000, nodes, tracks_sec, skel_sec)
	var meshes := MeshDecoder.parse_all(bytes)
	check_eq(meshes.size(), 1, "skinned mesh parsed")
	if meshes.is_empty():
		return

	var sk: Dictionary = meshes[0]["skeleton"]
	check(not sk.is_empty(), "skeleton decoded")
	check_eq(sk["tagged"], true, "tagged v2 layout")
	check_eq(sk["max_influences"], 2, "max_influences")
	var bones: Array = sk["bones"]
	check_eq(bones.size(), 2, "2 bones")
	if bones.size() == 2:
		check_eq(bones[0]["name"], "Scene Root", "bone 0 name")
		check_eq(bones[0]["parent"], -1, "bone 0 parent")
		check_eq(bones[1]["name"], "Bip01 L Thigh", "bone 1 name")
		check_eq(bones[1]["parent"], 0, "bone 1 parent")
	check_eq(sk["offsets"], PackedInt32Array([0, 1, 3, 4]), "CSR offsets")
	check_eq(sk["inf_bones"], PackedInt32Array([0, 0, 1, 1]), "influence bones")
	check_eq((sk["inf_normals"] as PackedVector3Array).size(), 4, "4 bone-local normals")

	# Build, export to .glb, reload, and verify Skeleton3D + Skin + AnimationPlayer + loop mode.
	var empty_tex: Array[Texture2D] = []
	var scene := MeshBuilder.build(meshes, empty_tex, empty_tex)
	var tmp_path := TestCase.tmp_dir().path_join("synth_skinned.glb")
	DirAccess.make_dir_recursive_absolute(tmp_path.get_base_dir())
	check_eq(MeshBuilder.save_glb(scene, tmp_path), OK, "save synthetic skinned glb")
	scene.free()

	var loaded := MeshBuilder.load_glb(tmp_path)
	DirAccess.remove_absolute(tmp_path)
	check(loaded != null, "load synthetic skinned glb")
	if loaded == null:
		return
	var skel := loaded.find_child("Skeleton3D", true, false) as Skeleton3D
	check(skel != null, "loaded has Skeleton3D")
	if skel != null:
		check_eq(skel.get_bone_count(), 2, "loaded bone count")
		check_eq(skel.find_bone("Bip01 L Thigh"), 1, "loaded bone name preserved")
	var ap := loaded.find_child("AnimationPlayer", true, false) as AnimationPlayer
	check(ap != null and ap.has_animation("Walk"), "loaded has Walk animation")
	if ap != null and ap.has_animation("Walk") and skel != null:
		var anim := ap.get_animation("Walk")
		check_eq(anim.loop_mode, Animation.LOOP_LINEAR, "Walk loop_mode restored across glTF")
		ap.play("Walk")
		ap.seek(0.0, true)
		var y0 := _bone_global_pose(skel, 1).origin.y
		ap.seek(0.95, true)
		var y1 := _bone_global_pose(skel, 1).origin.y
		check(y1 > y0 + 0.3, "bone moves along Y during Walk (y0=%.3f, y1=%.3f)" % [y0, y1])
	loaded.free()


## Godot's glTF loader drops a clip's track whose keys all equal the bone rest; load_glb must put it
## back, or the bone keeps the previous clip's pose (THE-156: a teacher walked bent over after Idle).
func test_rest_track_survives_glb_round_trip() -> void:
	var half := sqrt(0.5)
	var tracks_sec := _make_track_section(
		"Bip01 L Thigh", 2.0, 30.0,
		[[0.0, 1.0, 0.0, 0.0, 0.0], [1.0, 1.0, 0.0, 0.0, 0.0], [2.0, 0.0, 0.0, 0.0, 0.5]],
		[[0.0, 1.0, 0.0, 0.0, 0.0, 1.0], [1.0, 1.0, 0.0, 0.0, 0.0, 1.0], [2.0, 0.0, half, 0.0, 0.0, half]],
		[],
		[]
	)
	# Walk holds the thigh at rest (so Godot drops both its tracks); Bend lifts and turns it.
	var clip_blob := _make_clip_blob([
		{"name": "Walk", "type": 4, "mode": 1, "fps": 30.0, "duration": 1.0, "arg": 1},
		{"type": 1, "mode": 1, "start_frame": 0, "frames": 30, "fps": 30.0, "duration": 1.0},
		{"name": "Bend", "type": 4, "mode": 1, "fps": 30.0, "duration": 1.0, "arg": 1},
		{"type": 1, "mode": 1, "start_frame": 30, "frames": 30, "fps": 30.0, "duration": 1.0},
	])
	var ident := PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0])
	var nodes: Array[Dictionary] = [{"id": 63, "matrix": ident, "data": clip_blob}]
	var meshes := \
			MeshDecoder.parse_all(_make_base_mesh_bytes(0x8000 | 0x10000, nodes, tracks_sec, _make_skeleton_section()))
	var empty_tex: Array[Texture2D] = []
	var scene := MeshBuilder.build(meshes, empty_tex, empty_tex)
	var tmp_path := TestCase.tmp_dir().path_join("synth_rest_track.glb")
	DirAccess.make_dir_recursive_absolute(tmp_path.get_base_dir())
	check_eq(MeshBuilder.save_glb(scene, tmp_path), OK, "save synthetic glb")
	scene.free()
	var loaded := MeshBuilder.load_glb(tmp_path)
	DirAccess.remove_absolute(tmp_path)
	check(loaded != null, "load synthetic glb")
	if loaded == null:
		return
	var skel := loaded.find_child("Skeleton3D", true, false) as Skeleton3D
	var ap := loaded.find_child("AnimationPlayer", true, false) as AnimationPlayer
	check(skel != null and ap != null and ap.has_animation("Walk") and ap.has_animation("Bend"), "loaded Walk and Bend")
	if skel != null and ap != null and ap.has_animation("Walk") and ap.has_animation("Bend"):
		var rest := skel.get_bone_rest(1).basis.get_rotation_quaternion()
		ap.play("Bend")
		ap.seek(0.95, true)
		check(not skel.get_bone_pose_rotation(1).is_equal_approx(rest), "Bend turns the thigh")
		ap.play("Walk")
		ap.seek(0.5, true)
		check(skel.get_bone_pose_rotation(1).is_equal_approx(rest), "Walk after Bend puts the thigh back at rest")
	loaded.free()


## Every person model's walk: the clip exists, has keys, moves the feet in turn, and no other clip's
## pose leaks into it (a bone one clip animates must be keyed in every clip, see above).
func test_people_walk_clips() -> void:
	var people := OS.get_environment("ST_IMPORT").path_join("people")
	if OS.get_environment("ST_IMPORT").is_empty() or not DirAccess.dir_exists_absolute(people):
		skip("ST_IMPORT is not set")
		return
	var models := 0
	for cat in DirAccess.get_directories_at(people):
		for model_name in DirAccess.get_directories_at(people.path_join(cat)):
			var glb := people.path_join(cat).path_join(model_name).path_join(model_name + ".glb")
			if not FileAccess.file_exists(glb):
				continue
			models += 1
			var scene := MeshBuilder.load_glb(glb)
			check(scene != null, model_name + ": loads")
			if scene == null:
				continue
			var skel := scene.find_child("Skeleton3D", true, false) as Skeleton3D
			var ap := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
			var walk := ""
			if ap != null:
				for clip_name in ap.get_animation_list():
					if String(clip_name).to_lower() == "walk":
						walk = clip_name
			check(skel != null and not walk.is_empty(), model_name + ": has a skeleton and a walk clip")
			if skel == null or walk.is_empty():
				scene.free()
				continue
			var anim := ap.get_animation(walk)
			check(anim.length > 0.0 and anim.get_track_count() > 0, model_name + ": walk has keys")
			var lf := skel.find_bone("Bip01 L Foot")
			var rf := skel.find_bone("Bip01 R Foot")
			check(lf >= 0 and rf >= 0, model_name + ": has both feet")
			if lf < 0 or rf < 0:
				scene.free()
				continue
			var poses: Array[Array] = []
			var left_lower := false
			var right_lower := false
			for k in 8:
				ap.play(walk)
				ap.seek(anim.length * k / 8.0, true)
				var ly := _bone_global_pose(skel, lf).origin.y
				var ry := _bone_global_pose(skel, rf).origin.y
				left_lower = left_lower or ly < ry - 0.03
				right_lower = right_lower or ry < ly - 0.03
				var pose: Array[Transform3D] = []
				for b in skel.get_bone_count():
					pose.append(skel.get_bone_pose(b))
				poses.append(pose)
			check(left_lower and right_lower, model_name + ": walk moves the feet in turn")
			for other in ap.get_animation_list():
				if other == walk:
					continue
				ap.play(other)
				ap.seek(ap.get_animation(other).length * 0.5, true)
				ap.play(walk)
				ap.seek(anim.length * 3 / 8.0, true)
				var same := true
				for b in skel.get_bone_count():
					same = same and skel.get_bone_pose(b).is_equal_approx(poses[3][b])
				check(same, "%s: walk after %s matches walk alone" % [model_name, other])
			scene.free()
	check(models >= 20, "checked every person model (%d)" % models)


func test_decode_clips_synthetic() -> void:
	var blob := _make_clip_blob([
		{"name": "Walk", "type": 4, "mode": 1, "fps": 40.0, "duration": 0.725, "arg": 1},
		{"type": 1, "mode": 1, "start_frame": 3, "frames": 29, "fps": 40.0, "duration": 0.725},
		{"name": "Cleanback", "type": 4, "mode": 4, "fps": 30.0, "duration": 6.7, "arg": 2},
		{"type": 1, "mode": 4, "start_frame": 0, "frames": 201, "fps": 30.0, "duration": 6.7},
		{"type": 3, "mode": 0, "start_frame": 140, "frames": 21, "fps": 30.0, "duration": 0.7, "arg": 177},
		{"name": "Sign", "type": 4, "mode": 1, "fps": 5.0, "duration": 2.0, "arg": 1},
		{"name": "tex", "type": 2, "mode": 1, "start_frame": 0, "frames": 10, "fps": 5.0, "duration": 2.0, "arg": 3},
	])
	var clips := MeshDecoder.decode_clips({"id": 63, "data": blob})
	check_eq(clips.size(), 3, "3 clips decoded")
	if clips.size() != 3:
		return
	check_eq(clips[0]["name"], "Walk", "clip 0 name")
	check_eq(clips[0]["mode"], 1, "clip 0 mode")
	var seg0: Array = clips[0]["segments"]
	check_eq(seg0.size(), 1, "clip 0 segment count")
	check_eq(seg0[0]["start_frame"], 3, "clip 0 start_frame")
	check_eq(seg0[0]["frames"], 29, "clip 0 frames")
	check_eq(clips[1]["name"], "Cleanback", "clip 1 name")
	check_eq(clips[1]["mode"], 4, "clip 1 reverse mode")
	var seg1: Array = clips[1]["segments"]
	check_eq(seg1.size(), 2, "clip 1 has 2 segments")
	check_eq(seg1[1]["type"], 3, "clip 1 seg 1 type")
	check_eq(seg1[1]["arg"], 177, "clip 1 seg 1 arg")
	var seg2: Array = clips[2]["segments"]
	check_eq(seg2[0]["type"], 2, "clip 2 multitexture segment type")
	check_eq(seg2[0]["name"], "tex", "clip 2 seg name")
	check_eq(seg2[0]["arg"], 3, "clip 2 seg arg")


func test_decode_clips_rejects_malformed() -> void:
	expected_errors = 1
	check(MeshDecoder.decode_clips({"id": 63, "data": PackedByteArray([1, 0, 0, 0, 5, 6])}).is_empty(),
			"truncated clip blob must fail")


func test_viewer_clip_picker_and_world_tree_pose_synthetic() -> void:
	var dir := TestCase.tmp_dir().path_join("anim_viewer_world_synth")
	ImportJob.remove_dir_recursive(dir)

	# Build a synthetic animated tree .glb with Clean (grows trunk and shows leaves at end) + Idle.
	var tree_root := Node3D.new()
	tree_root.name = "Tree"
	var trunk := MeshInstance3D.new()
	trunk.name = "Trunk"
	trunk.mesh = BoxMesh.new()
	tree_root.add_child(trunk)
	var leaves := MeshInstance3D.new()
	leaves.name = "Leaves"
	leaves.mesh = BoxMesh.new()
	trunk.add_child(leaves)

	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	tree_root.add_child(ap)
	var lib := AnimationLibrary.new()

	var clean := Animation.new()
	clean.length = 2.0
	clean.loop_mode = Animation.LOOP_NONE
	var t_sc := clean.add_track(Animation.TYPE_SCALE_3D)
	clean.track_set_path(t_sc, NodePath("Trunk"))
	clean.scale_track_insert_key(t_sc, 0.0, Vector3.ONE)
	clean.scale_track_insert_key(t_sc, 2.0, Vector3(2.0, 4.0, 2.0))
	var t_vis := clean.add_track(Animation.TYPE_VALUE)
	clean.track_set_path(t_vis, NodePath("Trunk/Leaves:visible"))
	clean.track_set_interpolation_type(t_vis, Animation.INTERPOLATION_NEAREST)
	clean.track_insert_key(t_vis, 0.0, false)
	clean.track_insert_key(t_vis, 1.5, true)
	lib.add_animation("Clean", clean)

	var idle := Animation.new()
	idle.length = 1.0
	idle.loop_mode = Animation.LOOP_LINEAR
	var t_pos := idle.add_track(Animation.TYPE_POSITION_3D)
	idle.track_set_path(t_pos, NodePath("Trunk"))
	idle.position_track_insert_key(t_pos, 0.0, Vector3.ZERO)
	idle.position_track_insert_key(t_pos, 1.0, Vector3(0.0, 0.2, 0.0))
	lib.add_animation("Idle", idle)

	ap.add_animation_library("", lib)
	tree_root.set_meta("extras",
			{"st_clip_loops": {"Clean": int(Animation.LOOP_NONE), "Idle": int(Animation.LOOP_LINEAR)}})

	var tree_glb := dir.path_join("terrain/sample/oak.glb")
	DirAccess.make_dir_recursive_absolute(tree_glb.get_base_dir())
	check_eq(MeshBuilder.save_glb(tree_root, tree_glb), OK, "save synthetic animated tree glb")
	tree_root.free()

	# Also save a static glb to check clip picker hides for static models.
	var static_root := Node3D.new()
	var smi := MeshInstance3D.new()
	smi.name = "Box"
	smi.mesh = BoxMesh.new()
	static_root.add_child(smi)
	var terrain_glb := dir.path_join("terrain/sample/terrain.glb")
	check_eq(MeshBuilder.save_glb(static_root, terrain_glb), OK, "save synthetic terrain glb")
	static_root.free()

	# Test Viewer clip picker
	var packed_viewer: PackedScene = load(_VIEWER_SCENE_PATH)
	check(packed_viewer != null, "viewer.tscn loads")
	if packed_viewer != null:
		var viewer := packed_viewer.instantiate()
		viewer.call("set_import_dir", dir)
		check(bool(viewer.call("select_glb", tree_glb)), "select animated tree in viewer")
		var picker: OptionButton = viewer.call("get_clip_picker")
		var clip_row: Control = viewer.get_node("Tabs/Models/InfoRow/MetaBox/ClipRow")
		var v_ap: AnimationPlayer = viewer.call("get_animation_player")
		check(clip_row.visible, "ClipRow visible for animated model")
		check_eq(picker.item_count, 2, "picker lists 2 clips")
		check_eq(picker.get_item_text(picker.selected), "Idle", "defaults to Idle clip")
		check(v_ap != null and v_ap.is_playing() and v_ap.current_animation == "Idle", "Idle playing")
		check(bool(viewer.call("select_clip", "Clean")), "select Clean clip in viewer")
		if v_ap != null:
			check_eq(v_ap.current_animation, "Clean", "Clean is active")
			check_eq(v_ap.get_animation("Clean").loop_mode, Animation.LOOP_LINEAR, "viewer loops chosen clip")

		check(bool(viewer.call("select_glb", terrain_glb)), "select static glb in viewer")
		check(not clip_row.visible, "ClipRow hidden for static model")
		viewer.free()

	# Test World posing animated tree xref
	var levels_rows := [
		["General", [["NumLevels", "1"]]],
		["Level01", [
			["Name", "Sample"],
			["UniqueName", "Sample"],
			["ScenarioName", "data/Scenario/Sample.ini"],
		]],
	]
	var scenario_rows := [
		["ScenarioName", "Sample"],
		["LightMultiplier", "1,1,1"],
		["NumTerrainMeshes", "1"],
		["TerrainMesh0", "data/terrain/Sample/terrain.mesh"],
	]
	var nodes_json := [{
		"mesh": 0, "id": 1020,
		"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 5, 10, 0],
		"kind": "xref", "file": "oak.mesh", "name": "oak_tree",
	}]
	check(_write_text(dir.path_join("terrain/levels.json"), JSON.stringify(levels_rows)), "write levels.json")
	check(_write_text(dir.path_join("scenario/sample.json"), JSON.stringify(scenario_rows)), "write sample.json")
	check(_write_text(dir.path_join("terrain/sample/terrain.nodes.json"), JSON.stringify(nodes_json)), "write nodes.json")

	var world := World.new()
	check(world.load_scenario(dir, "Sample"), "load synthetic world with animated tree")
	var oak := world.get_node_or_null("Attachments/oak_tree") as Node3D
	check(oak != null, "oak_tree attachment exists")
	if oak != null:
		var oak_trunk := oak.find_child("Trunk", true, false) as Node3D
		var oak_leaves := oak.find_child("Leaves", true, false) as Node3D
		check(oak_trunk != null and oak_trunk.scale.y > 3.5,
				"World poses tree at end of Clean (trunk.scale=%s)" % str(oak_trunk.scale if oak_trunk else Vector3.ZERO))
		check(oak_leaves != null and oak_leaves.visible, "World tree leaves visible at end of Clean")
	world.free()
	ImportJob.remove_dir_recursive(dir)


func test_all_skeletons_and_clips_match_python() -> void:
	var root := TestCase.st_data()
	if root.is_empty():
		skip("ST_DATA is not set")
		return
	var repo := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	var script := repo.path_join("tools/mesh2obj.py")
	var output: Array = []
	var code := OS.execute("python3", ["-I", script, "--skeleton", root], output)
	check_eq(code, 0, "mesh2obj.py --skeleton failed")
	if code != 0:
		return

	var py_by_file: Dictionary = {}
	var raw := ""
	for part in output:
		raw += str(part)
		if not raw.ends_with("\n"):
			raw += "\n"
	for line in raw.split("\n"):
		if line.strip_edges().is_empty():
			continue
		var parsed: Variant = JSON.parse_string(line)
		if not parsed is Dictionary:
			check(false, "cannot parse --skeleton line: %s" % line.left(120))
			continue
		var row := parsed as Dictionary
		var rel := String(row["source"])
		if not py_by_file.has(rel):
			py_by_file[rel] = {}
		(py_by_file[rel] as Dictionary)[int(row["mesh"])] = row

	var checked_meshes := 0
	for rel: String in py_by_file:
		var ms := MeshDecoder.parse_all(FileAccess.get_file_as_bytes(root.path_join(rel)))
		var clips_by_mi: Dictionary = {}
		for crow in MeshDecoder.decoded_clips(ms):
			var mi := int(crow["mesh"])
			if not clips_by_mi.has(mi):
				clips_by_mi[mi] = []
			(clips_by_mi[mi] as Array).append_array(crow["clips"] as Array)

		var expected_map: Dictionary = py_by_file[rel]
		for mi_var in expected_map:
			checked_meshes += 1
			var mi := int(mi_var)
			var py_row: Dictionary = expected_map[mi]
			var m := ms[mi]
			var label := "%s[%d]" % [rel, mi]

			if py_row.has("bones"):
				var gd_sk: Dictionary = m["skeleton"]
				check(not gd_sk.is_empty(), label + ": has skeleton")
				var py_bones: Array = py_row["bones"]
				var gd_bones: Array = gd_sk.get("bones", [])
				check_eq(gd_bones.size(), py_bones.size(), label + ": bone count")
				if gd_bones.size() == py_bones.size():
					for bi in gd_bones.size():
						check_eq(String(gd_bones[bi]["name"]), String(py_bones[bi]["name"]), "%s bone[%d] name" % [label, bi])
						check_eq(int(gd_bones[bi]["parent"]), int(py_bones[bi]["parent"]), "%s bone[%d] parent" % [label, bi])
				var py_skin: Dictionary = py_row["skin"]
				check_eq(int(gd_sk.get("max_influences", -1)), int(py_skin["max_influences"]), label + ": max_influences")
				check_eq((gd_sk.get("inf_bones", PackedInt32Array()) as PackedInt32Array).size(), int(py_skin["influences"]),
						label + ": influence count")

			if py_row.has("tracks"):
				var py_trs: Array = py_row["tracks"]
				var gd_trs: Array = m["tracks"]
				check_eq(gd_trs.size(), py_trs.size(), label + ": track count")
				if gd_trs.size() == py_trs.size():
					for ti in gd_trs.size():
						var gt: Dictionary = gd_trs[ti]
						var pt: Dictionary = py_trs[ti]
						check_eq(String(gt["name"]), String(pt["name"]), "%s track[%d] name" % [label, ti])
						check_eq((gt["pos"] as PackedFloat32Array).size() / 5, int(pt["pos_keys"]), "%s track[%d] pos_keys" % [label, ti])
						check_eq((gt["rot"] as PackedFloat32Array).size() / 6, int(pt["rot_keys"]), "%s track[%d] rot_keys" % [label, ti])
						check_eq((gt["scale"] as PackedFloat32Array).size() / 11, int(pt["scale_keys"]),
								"%s track[%d] scale_keys" % [label, ti])
						check_eq((gt["vis"] as PackedFloat32Array).size() / 4, int(pt["vis_keys"]), "%s track[%d] vis_keys" % [label, ti])

			if py_row.has("clips"):
				var py_cs: Array = py_row["clips"]
				var gd_cs: Array = clips_by_mi.get(mi, [])
				check_eq(gd_cs.size(), py_cs.size(), label + ": clip count")
				if gd_cs.size() == py_cs.size():
					for ci in gd_cs.size():
						var gc: Dictionary = gd_cs[ci]
						var pc: Dictionary = py_cs[ci]
						check_eq(String(gc["name"]), String(pc["name"]), "%s clip[%d] name" % [label, ci])
						check_eq(int(gc["mode"]), int(pc["mode"]), "%s clip[%d] mode" % [label, ci])
						check_eq((gc["segments"] as Array).size(), (pc["segments"] as Array).size(), "%s clip[%d] segs" % [label, ci])

	check(checked_meshes >= 1000, "verified >= 1000 animated/skinned meshes (got %d)" % checked_meshes)


static func _import_single_mesh_to_glb(mesh_path: String, out_glb: String) -> Error:
	var meshes := MeshDecoder.parse_all(FileAccess.get_file_as_bytes(mesh_path))
	if meshes.is_empty():
		return ERR_PARSE_ERROR
	var mesh_dir := mesh_path.get_base_dir()
	var lib_name := String(meshes[0]["library"]).get_file().to_lower()
	var textures: Array[Texture2D] = []
	if not lib_name.is_empty():
		for fname in DirAccess.get_files_at(mesh_dir):
			if fname.to_lower() == lib_name:
				var entries := MobReader.entries(FileAccess.get_file_as_bytes(mesh_dir.path_join(fname)))
				for e in entries:
					var img := TexDecoder.decode(e["blob"] as PackedByteArray)
					if img != null and img.is_compressed():
						img.decompress()
					textures.append(ImageTexture.create_from_image(img) if img != null else null)
				break
	var empty_lm: Array[Texture2D] = []
	var scene := MeshBuilder.build(meshes, textures, empty_lm)
	DirAccess.make_dir_recursive_absolute(out_glb.get_base_dir())
	var err := MeshBuilder.save_glb(scene, out_glb)
	scene.free()
	return err


func test_normal_male_walk_glb_round_trip() -> void:
	var data_root := TestCase.st_data()
	if data_root.is_empty():
		skip("ST_DATA is not set")
		return
	var mesh_path := data_root.path_join("Data/People/STUDENTS/Normal_Male/Normal_Male.MESH")
	var glb_path := TestCase.tmp_dir().path_join("normal_male_anim.glb")
	check_eq(_import_single_mesh_to_glb(mesh_path, glb_path), OK, "import Normal_Male to glb")
	if not FileAccess.file_exists(glb_path):
		return

	var loaded := MeshBuilder.load_glb(glb_path)
	DirAccess.remove_absolute(glb_path)
	check(loaded != null, "load Normal_Male glb")
	if loaded == null:
		return

	var skel := loaded.find_child("Skeleton3D", true, false) as Skeleton3D
	var ap := loaded.find_child("AnimationPlayer", true, false) as AnimationPlayer
	check(skel != null, "Normal_Male has Skeleton3D")
	check(ap != null, "Normal_Male has AnimationPlayer")
	if skel != null and ap != null:
		check_eq(skel.get_bone_count(), 77, "Normal_Male bone count")
		check(ap.has_animation("Walk"), "Normal_Male has Walk clip")
		check(ap.has_animation("Idle"), "Normal_Male has Idle clip")
		var lf := skel.find_bone("Bip01 L Foot")
		var rf := skel.find_bone("Bip01 R Foot")
		check(lf >= 0 and rf >= 0, "found Bip01 L Foot and Bip01 R Foot")
		if ap.has_animation("Walk") and lf >= 0 and rf >= 0:
			var walk := ap.get_animation("Walk")
			check_eq(walk.loop_mode, Animation.LOOP_LINEAR, "Walk clip loops")
			ap.play("Walk")
			var left_lower := false
			var right_lower := false
			var max_diff := 0.0
			for k in 8:
				var ts := walk.length * float(k) / 8.0
				ap.seek(ts, true)
				var ly := _bone_global_pose(skel, lf).origin.y
				var ry := _bone_global_pose(skel, rf).origin.y
				if ly < ry - 0.02:
					left_lower = true
				if ry < ly - 0.02:
					right_lower = true
				max_diff = maxf(max_diff, absf(ly - ry))
			check(left_lower, "left foot is lower than right foot at some Walk sample")
			check(right_lower, "right foot is lower than left foot at some Walk sample")
			check(max_diff > 0.08, "clear vertical foot stride during Walk (max_diff=%.3f)" % max_diff)

		# Verify prop visibility tracks work across clips without errors.
		var tray := loaded.find_child("JOINT_TRAY2", true, false) as Node3D
		if tray != null and ap.has_animation("Burger_Walk"):
			ap.play("Walk")
			ap.seek(0.1, true)
			check(not tray.visible, "tray hidden during Walk")
			ap.play("Burger_Walk")
			ap.seek(0.1, true)
			check(tray.visible, "tray visible during Burger_Walk")
	loaded.free()


func test_tree_and_farmland_attachment_clips() -> void:
	var data_root := TestCase.st_data()
	if data_root.is_empty():
		skip("ST_DATA is not set")
		return

	# 1. Placeable decorative tree (has Clean/Dirty/Filthy clips posing canopy & scale).
	var oak_mesh := data_root.path_join("Data/Buildings/Decorative/Trees/Oak_Green/Green_Large.MESH")
	var oak_glb := TestCase.tmp_dir().path_join("green_large_tree.glb")
	check_eq(_import_single_mesh_to_glb(oak_mesh, oak_glb), OK, "import Green_Large tree to glb")
	if FileAccess.file_exists(oak_glb):
		var oak := MeshBuilder.load_glb(oak_glb)
		DirAccess.remove_absolute(oak_glb)
		check(oak != null, "load Green_Large glb")
		if oak != null:
			var ap := oak.find_child("AnimationPlayer", true, false) as AnimationPlayer
			check(ap != null and ap.has_animation("Clean"), "Green_Large has Clean clip")
			check(World.pose_attachment(oak), "World.pose_attachment poses Green_Large")
			var trunk := oak.find_child("JOINT_OakExtraLargeTrunk", true, false) as Node3D
			var leaves := oak.find_child("JOINT_LeafColor", true, false) as Node3D
			var dirty := oak.find_child("JOINT_OakExtraLargeDirty", true, false) as Node3D
			check(trunk != null and trunk.scale.y > 3.5, "Green_Large trunk grown at Clean end")
			check(leaves != null and leaves.visible, "Green_Large canopy visible at Clean end")
			check(dirty != null and not dirty.visible, "Green_Large dirty canopy hidden at Clean end")
			oak.free()

	# 2. Farmland terrain attachment tree (static pre-posed mesh on disc) loads and passes pose_attachment cleanly.
	var farm_tree := data_root.path_join("Data/Terrain/FARMLAND/Farmland_TREES_OakLargeOrange.mesh")
	var farm_glb := TestCase.tmp_dir().path_join("farmland_oak.glb")
	check_eq(_import_single_mesh_to_glb(farm_tree, farm_glb), OK, "import Farmland oak attachment")
	if FileAccess.file_exists(farm_glb):
		var loaded := MeshBuilder.load_glb(farm_glb)
		DirAccess.remove_absolute(farm_glb)
		check(loaded != null, "load Farmland oak glb")
		if loaded != null:
			World.pose_attachment(loaded)
			loaded.free()

	# 3. Animated terrain attachment (City car xref) plays its Idle clip cleanly.
	var car_mesh := data_root.path_join("Data/Terrain/CITY/cars_Car01.mesh")
	var car_glb := TestCase.tmp_dir().path_join("city_car01.glb")
	check_eq(_import_single_mesh_to_glb(car_mesh, car_glb), OK, "import City car terrain attachment")
	if FileAccess.file_exists(car_glb):
		var car := MeshBuilder.load_glb(car_glb)
		DirAccess.remove_absolute(car_glb)
		check(car != null, "load City car glb")
		if car != null:
			check(World.pose_attachment(car), "City car Idle clip plays without errors")
			car.free()
