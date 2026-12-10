extends TestCase
## Unit tests and full-disc manifest/builder verification for MeshDecoder and MeshBuilder.


func _md5(data: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	if not data.is_empty():
		ctx.update(data)
	return ctx.finish().hex_encode()


## Builds a minimal valid version-53 mesh: 1 triangle, 3 vertices, 1 UV, no optional sections,
## flags 0x20000 with library "t_materials.mob".
func _tiny_mesh_bytes() -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(0xF0)
	b.encode_u32(0x00, 53)       # version
	b.encode_u32(0x04, 1)        # ntri
	b.encode_u32(0x08, 3)        # nvert
	b.encode_u32(0x10, 0)        # no face normals
	# center (0.5, 0.5, 0.0)
	b.encode_float(0x20, 0.5)
	b.encode_float(0x24, 0.5)
	b.encode_float(0x28, 0.0)
	# bbox min (0, 0, 0), max (1, 1, 0)
	b.encode_float(0x2C, 0.0)
	b.encode_float(0x30, 0.0)
	b.encode_float(0x34, 0.0)
	b.encode_float(0x38, 1.0)
	b.encode_float(0x3C, 1.0)
	b.encode_float(0x40, 0.0)
	b.encode_u32(0x4C, 0x20000)  # flags: material library present
	var name_bytes := "Scene Root".to_ascii_buffer()
	for i in name_bytes.size():
		b[0x50 + i] = name_bytes[i]
	b.encode_u32(0x74, 1)        # nuv
	b.encode_u32(0x7C, 0)        # nsmooth
	b.encode_u32(0xC4, 1)        # frames

	# Indices (6 bytes): (0, 1, 2)
	var idx := PackedByteArray()
	idx.resize(6)
	idx.encode_u16(0, 0)
	idx.encode_u16(2, 1)
	idx.encode_u16(4, 2)
	b.append_array(idx)

	# Positions (36 bytes, Z-up): (0,0,0), (0,1,0), (1,0,0)
	# (c - a) x (b - a) = (1,0,0) x (0,1,0) = (0,0,+1) -> Godot +Y (0,1,0).
	var pos := PackedByteArray()
	pos.resize(36)
	pos.encode_float(0, 0.0);  pos.encode_float(4, 0.0);  pos.encode_float(8, 0.0)
	pos.encode_float(12, 0.0); pos.encode_float(16, 1.0); pos.encode_float(20, 0.0)
	pos.encode_float(24, 1.0); pos.encode_float(28, 0.0); pos.encode_float(32, 0.0)
	b.append_array(pos)

	# Triangles (40 bytes): material = NO_MATERIAL, 3 corners (uv, smooth, ARGB)
	var tri := PackedByteArray()
	tri.resize(40)
	tri.encode_u32(0, 0xFFFFFFFF)
	tri.encode_u32(4, 0);  tri.encode_u32(8, 0);  tri.encode_u32(12, 0xFF112233)
	tri.encode_u32(16, 0); tri.encode_u32(20, 0); tri.encode_u32(24, 0x80445566)
	tri.encode_u32(28, 0); tri.encode_u32(32, 0); tri.encode_u32(36, 0xFFFFFFFF)
	b.append_array(tri)

	# UVs (8 bytes): (0.25, 0.75)
	var uv := PackedByteArray()
	uv.resize(8)
	uv.encode_float(0, 0.25)
	uv.encode_float(4, 0.75)
	b.append_array(uv)

	# Material library name (64 bytes, NUL-terminated)
	var lib := PackedByteArray()
	lib.resize(64)
	var lib_bytes := "t_materials.mob".to_ascii_buffer()
	for i in lib_bytes.size():
		lib[i] = lib_bytes[i]
	b.append_array(lib)
	return b


func test_tiny_mesh_parse() -> void:
	var bytes := _tiny_mesh_bytes()
	var meshes := MeshDecoder.parse_all(bytes)
	check_eq(meshes.size(), 1, "mesh count")
	if meshes.size() != 1:
		return
	var m := meshes[0]
	check_eq(m["version"], 53, "version")
	check_eq(m["name"], "Scene Root", "name")
	check_eq(m["ntri"], 1, "ntri")
	check_eq(m["nvert"], 3, "nvert")
	check_eq(m["frames"], 1, "frames")
	check_eq(m["flags"], 0x20000, "flags")
	check_eq(m["library"], "t_materials.mob", "library")
	check_eq(m["end"], bytes.size(), "end")
	check_eq(m["indices"], PackedInt32Array([0, 1, 2]), "indices")
	check_eq(m["positions"], PackedVector3Array([
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.0, 1.0, 0.0),
		Vector3(1.0, 0.0, 0.0),
	]), "positions")
	check_eq(m["materials"], PackedInt32Array([-1]), "materials")
	check_eq(m["corner_uv"], PackedInt32Array([0, 0, 0]), "corner_uv")
	check_eq(m["corner_smooth"], PackedInt32Array([0, 0, 0]), "corner_smooth")
	check_eq(m["corner_color"], PackedColorArray([
		Color8(0x11, 0x22, 0x33, 0xFF),
		Color8(0x44, 0x55, 0x66, 0x80),
		Color8(0xFF, 0xFF, 0xFF, 0xFF),
	]), "corner_color")
	check_eq(m["uvs"], PackedVector2Array([Vector2(0.25, 0.75)]), "uvs")
	check((m["face_normals"] as PackedVector3Array).is_empty(), "face_normals empty")
	check((m["smooth"] as PackedInt32Array).is_empty(), "smooth empty")
	check((m["corner_refs"] as PackedInt32Array).is_empty(), "corner_refs empty")
	check((m["nodes"] as Array).is_empty(), "nodes empty")
	check((m["child_refs"] as PackedInt32Array).is_empty(), "child_refs empty")
	check_eq(m["parent"], -1, "root parent")
	check_eq(m["slot"], -1, "root slot")
	check_eq(m["local"], PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0]), "root local")
	check((m["lightmaps"] as Array).is_empty(), "lightmaps empty")
	var secs: Dictionary = m["sections"]
	check_eq(secs["indices"], [0xF0, 0xF6], "indices section")
	check_eq(secs["positions"], [0xF6, 0x11A], "positions section")
	check_eq(secs["tris"], [0x11A, 0x142], "tris section")
	check_eq(secs["uvs"], [0x142, 0x14A], "uvs section")


func test_truncated_mesh_is_rejected() -> void:
	expected_errors = 1
	var bytes := _tiny_mesh_bytes()
	var truncated := bytes.slice(0, bytes.size() - 10)
	check(MeshDecoder.parse_all(truncated).is_empty(), "truncated mesh must fail")


func test_bad_version_is_rejected() -> void:
	expected_errors = 1
	var bytes := _tiny_mesh_bytes()
	bytes.encode_u32(0, 99)
	check(MeshDecoder.parse_all(bytes).is_empty(), "unsupported version must fail")


func test_build_tiny_mesh() -> void:
	var meshes := MeshDecoder.parse_all(_tiny_mesh_bytes())
	var empty_tex: Array[Texture2D] = []
	var root := MeshBuilder.build(meshes, empty_tex, empty_tex)
	check_eq(root.get_child_count(), 1, "one MeshInstance3D child")
	if root.get_child_count() == 1:
		var mi := root.get_child(0) as MeshInstance3D
		check(mi != null, "child is MeshInstance3D")
		if mi != null and mi.mesh != null:
			check_eq(mi.name, &"Scene Root", "child name")
			check_eq(mi.mesh.get_surface_count(), 1, "surface count")
			var arrays := mi.mesh.surface_get_arrays(0)
			var surf_indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			check_eq(surf_indices.size(), 3, "1 triangle (3 indices)")
			check_eq(normals.size(), 3, "3 normals")
			for n in normals:
				# ArrayMesh quantizes normals with 16-bit octahedral encoding (~1.5e-5 error).
				check(n.distance_to(Vector3.UP) < 1e-3, "normal points to Godot +Y, got %s" % str(n))
	root.free()


func _synthetic_mesh_bytes(mesh_name: String, with_tri: bool, nodes: Array[Dictionary],
		child_refs: PackedInt32Array, library: String) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(0xF0)
	b.encode_u32(0x00, 53)
	b.encode_u32(0x04, 1 if with_tri else 0)
	b.encode_u32(0x08, 3 if with_tri else 0)
	b.encode_u32(0x4C, 0x20000 if not library.is_empty() else 0)
	var name_bytes := mesh_name.to_ascii_buffer()
	for i in name_bytes.size():
		b[0x50 + i] = name_bytes[i]
	b.encode_u32(0x74, 1 if with_tri else 0)
	b.encode_u32(0x94, nodes.size())
	b.encode_u32(0xB0, child_refs.size())
	b.encode_u32(0xC4, 1)

	if with_tri:
		var idx := PackedByteArray()
		idx.resize(6)
		idx.encode_u16(0, 0)
		idx.encode_u16(2, 1)
		idx.encode_u16(4, 2)
		b.append_array(idx)

		var pos := PackedByteArray()
		pos.resize(36)
		pos.encode_float(16, 1.0)
		pos.encode_float(24, 1.0)
		b.append_array(pos)

		var tri := PackedByteArray()
		tri.resize(40)
		tri.encode_u32(0, 0xFFFFFFFF)
		tri.encode_u32(12, 0xFFFFFFFF)
		tri.encode_u32(24, 0xFFFFFFFF)
		tri.encode_u32(36, 0xFFFFFFFF)
		b.append_array(tri)

		var uv := PackedByteArray()
		uv.resize(8)
		b.append_array(uv)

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
		var anim := PackedByteArray()
		anim.resize(nodes.size() * 4)
		b.append_array(anim)

	if not child_refs.is_empty():
		var refs := PackedByteArray()
		refs.resize(child_refs.size() * 4)
		for i in child_refs.size():
			refs.encode_u32(i * 4, child_refs[i])
		b.append_array(refs)

	if not library.is_empty():
		var lib := PackedByteArray()
		lib.resize(64)
		var lib_bytes := library.to_ascii_buffer()
		for i in lib_bytes.size():
			lib[i] = lib_bytes[i]
		b.append_array(lib)
	return b


func _compose_file_matrix(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(12)
	for i in 3:
		for j in 3:
			out[i * 3 + j] = a[i * 3] * b[j] + a[i * 3 + 1] * b[3 + j] + a[i * 3 + 2] * b[6 + j]
	for j in 3:
		out[9 + j] = a[9] * b[j] + a[10] * b[3 + j] + a[11] * b[6 + j] + b[9 + j]
	return out


func _file_to_godot_transform(m: PackedFloat32Array) -> Transform3D:
	var c := Basis(
		Vector3(1.0, 0.0, 0.0),
		Vector3(0.0, 0.0, -1.0),
		Vector3(0.0, 1.0, 0.0),
	)
	var r_t := Basis(
		Vector3(m[0], m[1], m[2]),
		Vector3(m[3], m[4], m[5]),
		Vector3(m[6], m[7], m[8]),
	)
	var t := Vector3(m[9], m[10], m[11])
	return Transform3D(c * r_t * c.inverse(), c * t)


func _transform_max_diff(a: Transform3D, b: Transform3D) -> float:
	var d := 0.0
	for pair in [
		[a.basis.x, b.basis.x],
		[a.basis.y, b.basis.y],
		[a.basis.z, b.basis.z],
		[a.origin, b.origin],
	]:
		var va: Vector3 = pair[0]
		var vb: Vector3 = pair[1]
		d = maxf(d, absf(va.x - vb.x))
		d = maxf(d, absf(va.y - vb.y))
		d = maxf(d, absf(va.z - vb.z))
	return d


func _collect_preorder(node: Node3D, out: Array[Node3D]) -> void:
	out.append(node)
	for child in node.get_children():
		if child is Node3D:
			_collect_preorder(child as Node3D, out)


func test_hierarchy_synthetic() -> void:
	var ident := PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0])
	# 90 deg around Z in file space + translate (1, 2, 3)
	var mat_a := PackedFloat32Array([0, 1, 0, -1, 0, 0, 0, 0, 1, 1, 2, 3])
	# 90 deg around X in file space + translate (4, 5, 6)
	var mat_b := PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, -1, 0, 4, 5, 6])
	var root_nodes: Array[Dictionary] = [
		{"id": 50002, "matrix": ident, "data": PackedByteArray([1, 2, 3, 4])},
		{"id": 0, "matrix": mat_a, "data": PackedByteArray()},
		{"id": 0, "matrix": mat_b, "data": PackedByteArray()},
	]
	var empty_nodes: Array[Dictionary] = []
	var bytes := _synthetic_mesh_bytes("Scene Root", false, root_nodes, PackedInt32Array([1, 2]), "t_materials.mob")
	bytes.append_array(_synthetic_mesh_bytes("ChildFirst,pixels=100", true, empty_nodes, PackedInt32Array(), ""))
	bytes.append_array(_synthetic_mesh_bytes("ChildSecond", false, empty_nodes, PackedInt32Array(), ""))

	var meshes := MeshDecoder.parse_all(bytes)
	check_eq(meshes.size(), 3, "3 meshes parsed")
	if meshes.size() != 3:
		return

	check_eq(meshes[0]["parent"], -1, "root parent")
	check_eq(meshes[0]["slot"], -1, "root slot")
	check_eq(meshes[0]["local"], ident, "root local")
	check_eq(meshes[0]["child_refs"], PackedInt32Array([1, 2]), "root child_refs")
	var parsed_nodes: Array[Dictionary] = meshes[0]["nodes"]
	check_eq(parsed_nodes.size(), 3, "root node count")
	check_eq(parsed_nodes[0]["id"], 50002, "node 0 id")
	check_eq(parsed_nodes[0]["data"], PackedByteArray([1, 2, 3, 4]), "node 0 data")

	# Child slots pair with children in REVERSE order: mesh 1 gets slot 2 (mat_b), mesh 2 gets slot 1 (mat_a).
	check_eq(meshes[1]["parent"], 0, "child 1 parent")
	check_eq(meshes[1]["slot"], 2, "child 1 slot (reverse pairing)")
	check_eq(meshes[1]["local"], mat_b, "child 1 local")
	check_eq(meshes[2]["parent"], 0, "child 2 parent")
	check_eq(meshes[2]["slot"], 1, "child 2 slot (reverse pairing)")
	check_eq(meshes[2]["local"], mat_a, "child 2 local")

	var empty_tex: Array[Texture2D] = []
	var scene := MeshBuilder.build(meshes, empty_tex, empty_tex)
	check_eq(scene.get_child_count(), 1, "one root mesh node under scene")
	if scene.get_child_count() == 1:
		var root_node := scene.get_child(0) as Node3D
		check(root_node != null and not (root_node is MeshInstance3D), "0-tri root is plain Node3D")
		if root_node != null:
			check_eq(root_node.name, &"Scene Root", "root node name")
			check(_transform_max_diff(root_node.transform, Transform3D.IDENTITY) <= 1e-6, "root transform is identity")
			check_eq(root_node.get_child_count(), 2, "root node has 2 children")
			if root_node.get_child_count() == 2:
				var c1 := root_node.get_child(0) as Node3D
				var c2 := root_node.get_child(1) as Node3D
				check(c1 is MeshInstance3D, "child 1 with triangle is MeshInstance3D")
				check(c2 != null and not (c2 is MeshInstance3D), "child 2 with 0 tris is plain Node3D")
				check_eq(c1.name, &"ChildFirst", "child 1 name stripped at comma")
				check_eq(c2.name, &"ChildSecond", "child 2 name")
				check(_transform_max_diff(c1.transform, _file_to_godot_transform(mat_b)) <= 1e-5,
						"child 1 transform mismatch: got %s expected %s" % [str(c1.transform), str(_file_to_godot_transform(mat_b))])
				check(_transform_max_diff(c2.transform, _file_to_godot_transform(mat_a)) <= 1e-5,
						"child 2 transform mismatch: got %s expected %s" % [str(c2.transform), str(_file_to_godot_transform(mat_a))])
	scene.free()


func test_child_ref_out_of_range_is_rejected() -> void:
	expected_errors = 1
	var ident := PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0])
	var nodes: Array[Dictionary] = [{"id": 0, "matrix": ident, "data": PackedByteArray()}]
	var bytes := _synthetic_mesh_bytes("Scene Root", false, nodes, PackedInt32Array([1]), "t_materials.mob")
	check(MeshDecoder.parse_all(bytes).is_empty(), "out-of-range child_ref must fail")


func test_orphan_mesh_outside_hierarchy_is_rejected() -> void:
	expected_errors = 1
	var empty_nodes: Array[Dictionary] = []
	var bytes := _synthetic_mesh_bytes("Scene Root", false, empty_nodes, PackedInt32Array(), "t_materials.mob")
	bytes.append_array(_synthetic_mesh_bytes("Orphan", false, empty_nodes, PackedInt32Array(), ""))
	check(MeshDecoder.parse_all(bytes).is_empty(), "mesh outside hierarchy must fail")


func test_all_meshes_match_manifest() -> void:
	var root := TestCase.st_data()
	if root == "":
		skip("ST_DATA is not set")
		return
	var repo := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	var script := repo.path_join("tools/mesh2obj.py")
	var output: Array = []
	var code := OS.execute("python3", ["-I", script, "--manifest", root], output)
	check_eq(code, 0, "mesh2obj.py --manifest failed")
	var raw := ""
	for part in output:
		raw += str(part)
		if not raw.ends_with("\n"):
			raw += "\n"
	var rows: Array[Dictionary] = []
	for text in raw.split("\n"):
		if text.strip_edges() == "":
			continue
		var parsed: Variant = JSON.parse_string(text)
		if typeof(parsed) != TYPE_DICTIONARY:
			check(false, "cannot parse manifest line: %s" % text.left(120))
			continue
		rows.append(parsed)
	check_eq(rows.size(), 1653, "number of manifest rows")

	var raw_files := {}
	var parsed_files := {}
	var parse_usec := 0
	for row in rows:
		var rel: String = row["file"]
		var idx := int(row["index"])
		if not parsed_files.has(rel):
			var file_bytes := FileAccess.get_file_as_bytes(root.path_join(rel))
			raw_files[rel] = file_bytes
			var before := Time.get_ticks_usec()
			parsed_files[rel] = MeshDecoder.parse_all(file_bytes)
			parse_usec += Time.get_ticks_usec() - before
		var meshes: Array[Dictionary] = parsed_files[rel]
		var label := "%s[%d]" % [rel, idx]
		if idx >= meshes.size():
			check(false, label + ": missing mesh index")
			continue
		var m := meshes[idx]
		var file_bytes: PackedByteArray = raw_files[rel]
		check_eq(m["version"], int(row["version"]), label + ": version")
		check_eq(m["name"], String(row["name"]), label + ": name")
		check_eq(m["ntri"], int(row["ntri"]), label + ": ntri")
		check_eq(m["nvert"], int(row["nvert"]), label + ": nvert")
		check_eq(m["frames"], int(row["frames"]), label + ": frames")
		check_eq(m["flags"], int(row["flags"]), label + ": flags")
		check_eq(m["library"], String(row["library"]), label + ": library")
		check_eq(m["end"], int(row["end"]), label + ": end")
		check_eq(m["parent"], int(row["parent"]), label + ": parent")
		check_eq(m["slot"], int(row["slot"]), label + ": slot")
		var local_mat: PackedFloat32Array = m["local"]
		var row_local: Array = row["local"]
		check_eq(local_mat.size(), 12, label + ": local size")
		check_eq(row_local.size(), 12, label + ": manifest local size")
		if local_mat.size() == 12 and row_local.size() == 12:
			for k in 12:
				check(absf(local_mat[k] - float(row_local[k])) <= 1e-6,
						"%s: local[%d] diff %s vs %s" % [label, k, str(local_mat[k]), str(row_local[k])])
		var mesh_base := 0 if idx == 0 else int(meshes[idx - 1]["end"])
		check_eq((m["child_refs"] as PackedInt32Array).size(), file_bytes.decode_u32(mesh_base + 0xB0),
				label + ": child_refs.size")
		check_eq((m["uvs"] as PackedVector2Array).size(), int(row["nuv"]), label + ": nuv")
		check_eq((m["lightmaps"] as Array).size(), int(row["lightmaps"]), label + ": lightmaps")
		var secs: Dictionary = m["sections"]
		for sec_name in ["indices", "positions", "tris", "uvs"]:
			var bounds: Array = secs[sec_name]
			var slice_md5 := _md5(file_bytes.slice(int(bounds[0]), int(bounds[1])))
			check_eq(slice_md5, String(row[sec_name + "_md5"]), label + ": " + sec_name + " md5")
		var pos_arr: PackedVector3Array = m["positions"]
		check_eq(_md5(pos_arr.to_byte_array()), String(row["positions_md5"]), label + ": positions.to_byte_array() md5")

	check_eq(parsed_files.size(), 306, "number of .mesh files parsed")
	for rel: String in parsed_files:
		var meshes: Array[Dictionary] = parsed_files[rel]
		var counts := PackedInt32Array()
		counts.resize(meshes.size())
		for m in meshes:
			var p: int = m["parent"]
			if p >= 0:
				counts[p] += 1
		for i in meshes.size():
			var ref_count := (meshes[i]["child_refs"] as PackedInt32Array).size()
			if rel.to_lower() == "data/objects/wind/wind.mesh" and i == 0:
				check_eq(ref_count, 2, "Wind.mesh[0] lists 2 child_refs")
			else:
				check_eq(ref_count, counts[i], "%s[%d]: child_refs.size matches child count" % [rel, i])
	print("MeshDecoder parsed %d files (%d meshes) in %d ms" % [parsed_files.size(), rows.size(), parse_usec / 1000])


func _find_file_ci(dir_path: String, target_name: String) -> String:
	var lower := target_name.to_lower()
	for fname in DirAccess.get_files_at(dir_path):
		if fname.to_lower() == lower:
			return dir_path.path_join(fname)
	return ""


func _load_mob_textures(mob_path: String) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	if mob_path == "":
		return out
	var entries := MobReader.entries(FileAccess.get_file_as_bytes(mob_path))
	for e in entries:
		var img := TexDecoder.decode(e["blob"])
		if img != null:
			out.append(ImageTexture.create_from_image(img))
		else:
			out.append(null)
	return out


func _count_triangles_recursive(node: Node) -> int:
	var total := 0
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var arrays := mi.mesh.surface_get_arrays(s)
				var idx: Variant = arrays[Mesh.ARRAY_INDEX]
				if idx != null and (idx as PackedInt32Array).size() > 0:
					total += (idx as PackedInt32Array).size() / 3
				else:
					var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					total += verts.size() / 3
	for child in node.get_children():
		total += _count_triangles_recursive(child)
	return total


func test_build_art_large_exterior() -> void:
	var data_root := TestCase.st_data()
	if data_root == "":
		skip("ST_DATA is not set")
		return
	var mesh_rel := "Data/Buildings/Academic/Art/Large/Art_Large_Exterior.mesh"
	var mesh_path := data_root.path_join(mesh_rel)
	var mesh_dir := mesh_path.get_base_dir()
	var meshes := MeshDecoder.parse_all(FileAccess.get_file_as_bytes(mesh_path))
	check(not meshes.is_empty(), "Art_Large_Exterior.mesh parsed")
	if meshes.is_empty():
		return

	var lib_name: String = meshes[0]["library"]
	var lib_path := _find_file_ci(mesh_dir, lib_name)
	check(lib_path != "", "found library %s" % lib_name)
	var suffix_idx := lib_name.to_lower().rfind("_materials.mob")
	var ltmap_name := lib_name.substr(0, suffix_idx) + "_LtMap.mob"
	var ltmap_path := _find_file_ci(mesh_dir, ltmap_name)
	check(ltmap_path != "", "found lightmap %s" % ltmap_name)

	var textures := _load_mob_textures(lib_path)
	var lightmaps := _load_mob_textures(ltmap_path)
	check(not textures.is_empty(), "decoded textures")
	check(not lightmaps.is_empty(), "decoded lightmaps")

	var scene := MeshBuilder.build(meshes, textures, lightmaps)
	var expected_ntri := 0
	var has_expected_aabb := false
	var expected_aabb := AABB()
	for m in meshes:
		var nt: int = m["ntri"]
		expected_ntri += nt
		if nt > 0:
			var bbox: Array = m["bbox"]
			var fmin: Vector3 = bbox[0]
			var fmax: Vector3 = bbox[1]
			var gmin := Vector3(fmin.x, fmin.z, -fmax.y)
			var gmax := Vector3(fmax.x, fmax.z, -fmin.y)
			var m_aabb := AABB(gmin, gmax - gmin)
			if not has_expected_aabb:
				expected_aabb = m_aabb
				has_expected_aabb = true
			else:
				expected_aabb = expected_aabb.merge(m_aabb)

	check_eq(expected_ntri, 1139, "expected file ntri")
	var built_tris := 0
	var has_built_aabb := false
	var built_aabb := AABB()
	for child in scene.get_children():
		var mi := child as MeshInstance3D
		check(mi != null and mi.mesh != null, "child is MeshInstance3D with mesh")
		if mi == null or mi.mesh == null:
			continue
		var aabb := mi.mesh.get_aabb()
		if not has_built_aabb:
			built_aabb = aabb
			has_built_aabb = true
		else:
			built_aabb = built_aabb.merge(aabb)
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var surf_idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			built_tris += surf_idx.size() / 3
			var uv2: Variant = arrays[Mesh.ARRAY_TEX_UV2]
			check(uv2 != null and not (uv2 as PackedVector2Array).is_empty(),
					"%s surface %d has TEX_UV2" % [mi.name, s])

	check_eq(built_tris, 1139, "built triangle count")
	check(has_built_aabb and has_expected_aabb, "both AABBs computed")
	if has_built_aabb and has_expected_aabb:
		check((built_aabb.position - expected_aabb.position).length() < 1e-3,
				"AABB position mismatch: built=%s expected=%s" % [str(built_aabb.position), str(expected_aabb.position)])
		check((built_aabb.end - expected_aabb.end).length() < 1e-3,
				"AABB end mismatch: built=%s expected=%s" % [str(built_aabb.end), str(expected_aabb.end)])

	var tmp_dir := TestCase.tmp_dir()
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	var glb_path := tmp_dir.path_join("art_large_exterior_%d.glb" % OS.get_process_id())
	var save_err := MeshBuilder.save_glb(scene, glb_path)
	check_eq(save_err, OK, "save_glb succeeded")
	if save_err == OK:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var load_err := doc.append_from_file(glb_path, state)
		check_eq(load_err, OK, "GLTFDocument.append_from_file succeeded")
		if load_err == OK:
			var loaded := doc.generate_scene(state)
			check(loaded != null, "GLTFDocument.generate_scene succeeded")
			if loaded != null:
				check_eq(_count_triangles_recursive(loaded), 1139, "round-tripped glb triangle count")
				loaded.free()
	if FileAccess.file_exists(glb_path):
		DirAccess.remove_absolute(glb_path)
	scene.free()


## Computes a Node3D's world transform relative to scene_root by walking its parent chain.
## (run.gd runs inside SceneTree._initialize() before root enters the tree, so Node3D.global_transform
## cannot be called directly without triggering !is_inside_tree().)
func _node_global_transform(node: Node3D, scene_root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != scene_root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func test_hierarchy_global_transforms() -> void:
	var data_root := TestCase.st_data()
	if data_root == "":
		skip("ST_DATA is not set")
		return
	var test_files := [
		"Data/Buildings/Entertainment/GoCart/Gocart_Exterior.MESH",
		"Data/Buildings/Decorative/Trees/Oak_Green/Green_Large.MESH",
		"Data/People/EMPLOYEES/Janitor/Janitor.MESH",
	]
	var empty_tex: Array[Texture2D] = []
	for rel: String in test_files:
		var mesh_path := data_root.path_join(rel)
		var meshes := MeshDecoder.parse_all(FileAccess.get_file_as_bytes(mesh_path))
		check(not meshes.is_empty(), "%s parsed" % rel)
		if meshes.is_empty():
			continue

		var world: Array[PackedFloat32Array] = []
		world.resize(meshes.size())
		for i in meshes.size():
			var local_mat: PackedFloat32Array = meshes[i]["local"]
			var p: int = meshes[i]["parent"]
			world[i] = local_mat if p < 0 else _compose_file_matrix(local_mat, world[p])

		var scene := MeshBuilder.build(meshes, empty_tex, empty_tex)
		var root_3d: Array[Node3D] = []
		for ch in scene.get_children():
			if ch is Node3D:
				root_3d.append(ch as Node3D)
		var is_skinned := not (meshes[0].get("skeleton", {}) as Dictionary).is_empty()
		if is_skinned:
			var skel := scene.find_child("Skeleton3D", true, false) as Skeleton3D
			check(skel != null, "%s: skinned mesh builds Skeleton3D" % rel)
			if skel != null:
				var bones: Array = (meshes[0]["skeleton"] as Dictionary)["bones"]
				check_eq(skel.get_bone_count(), bones.size(), "%s: bone count" % rel)
			var ap := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
			check(ap != null and not ap.get_animation_list().is_empty(), "%s: skinned mesh has animations" % rel)
		else:
			var nodes: Array[Node3D] = []
			check_eq(root_3d.size(), 1, "%s: scene has 1 root Node3D" % rel)
			if root_3d.size() == 1:
				_collect_preorder(root_3d[0], nodes)
			check_eq(nodes.size(), meshes.size(), "%s: built node count" % rel)
			if nodes.size() == meshes.size():
				for i in meshes.size():
					var p: int = meshes[i]["parent"]
					var expected_parent: Node = scene if p < 0 else nodes[p]
					check_eq(nodes[i].get_parent(), expected_parent, "%s[%d]: parent node" % [rel, i])
					var expect_mi := (meshes[i]["ntri"] as int) > 0
					check_eq(nodes[i] is MeshInstance3D, expect_mi, "%s[%d]: node class" % [rel, i])
					var actual_xf := _node_global_transform(nodes[i], scene)
					var expected_xf := _file_to_godot_transform(world[i])
					var diff := _transform_max_diff(actual_xf, expected_xf)
					check(diff <= 1e-4, "%s[%d]: global_transform diff %.6f (got %s, expected %s)" % [
						rel, i, diff, str(actual_xf), str(expected_xf)
					])
		scene.free()


func test_terrain_detail_layer_multiplies() -> void:
	var imp := OS.get_environment("ST_IMPORT")
	if imp.is_empty():
		skip("ST_IMPORT not set")
		return
	var scene := MeshBuilder.load_glb(imp.path_join("terrain/farmland/terrain.glb"))
	check(scene != null, "farmland terrain loads")
	if scene == null:
		return
	var mul := 0
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		for s in mesh.get_surface_count():
			var mat := mesh.surface_get_material(s) as BaseMaterial3D
			if mat != null and mat.blend_mode == BaseMaterial3D.BLEND_MODE_MUL:
				mul += 1
	check(mul > 0, "the detail map is restored as a multiply layer")
	scene.free()


static func _cstr(text: String) -> PackedByteArray:
	var out := text.to_ascii_buffer()
	out.append(0)
	return out


func test_decode_sun_node() -> void:
	var blob := PackedByteArray()
	blob.resize(16)
	blob.encode_u32(0, 1)
	blob.encode_float(4, 0.53)
	blob.encode_float(8, 1.0)
	blob.encode_float(12, 1000.0)
	var sun := MeshDecoder.decode_node({"id": 107, "blob": blob})
	check_eq(sun.get("kind"), "sun", "107 sun kind")
	var params: Array = sun.get("params", [])
	check_eq(params.size(), 4, "107 sun param count")
	if params.size() == 4:
		check_eq(int(params[0]), 1, "107 sun param 0")
		check(absf(float(params[1]) - 0.53) < 1e-5, "107 sun param 1")
		check(absf(float(params[2]) - 1.0) < 1e-5, "107 sun param 2")
		check(absf(float(params[3]) - 1000.0) < 1e-5, "107 sun param 3")


func test_decode_sun_node_too_short() -> void:
	expected_errors = 1
	check_eq(MeshDecoder.decode_node({"id": 107, "blob": PackedByteArray([1, 2, 3])}), {},
			"too-short 107 blob must fail")


func test_decode_node_synthetic() -> void:
	# 1020 xref with name
	var xref_blob := PackedByteArray()
	xref_blob.resize(16)
	xref_blob.encode_u32(0, 0x10)
	xref_blob.encode_u32(4, 0)
	xref_blob.encode_u32(8, 0x10)
	xref_blob.encode_u32(12, 16 + "CrestWave_crest.mesh".length() + 1)
	xref_blob.append_array(_cstr("CrestWave_crest.mesh"))
	xref_blob.append_array(_cstr("attach=xrefnode,crest\n\n"))
	var xref := MeshDecoder.decode_node({"id": 1020, "data": xref_blob})
	check_eq(xref, {"kind": "xref", "file": "CrestWave_crest.mesh", "name": "crest"}, "1020 xref")

	# 1020 xref without name
	var xref2_blob := PackedByteArray()
	xref2_blob.resize(16)
	xref2_blob.encode_u32(0, 0x10)
	xref2_blob.encode_u32(4, 0)
	xref2_blob.encode_u32(8, 0x10)
	xref2_blob.encode_u32(12, 16 + "cars_Car01.mesh".length() + 1)
	xref2_blob.append_array(_cstr("cars_Car01.mesh"))
	xref2_blob.append_array(_cstr("attach=xrefnode\n\n"))
	var xref2 := MeshDecoder.decode_node({"id": 1020, "data": xref2_blob})
	check_eq(xref2, {"kind": "xref", "file": "cars_Car01.mesh", "name": ""}, "1020 xref without name")

	# 50003 area
	var area_blob := PackedByteArray()
	area_blob.resize(24)
	area_blob.encode_float(0, -10.5)
	area_blob.encode_float(4, -20.25)
	area_blob.encode_float(8, -1.0)
	area_blob.encode_float(12, 30.5)
	area_blob.encode_float(16, 40.75)
	area_blob.encode_float(20, 2.0)
	area_blob.append_array(_cstr("camerabounds\n"))
	var area := MeshDecoder.decode_node({"id": 50003, "data": area_blob})
	check_eq(area.get("kind"), "area", "50003 kind")
	check_eq(area.get("name"), "camerabounds", "50003 name")
	check_eq(area.get("min"), [-10.5, -20.25, -1.0], "50003 min")
	check_eq(area.get("max"), [30.5, 40.75, 2.0], "50003 max")

	# 50000 point
	var pt := MeshDecoder.decode_node({"id": 50000, "data": _cstr("  gridentrance\r\n")})
	check_eq(pt, {"kind": "point", "text": "gridentrance"}, "50000 point")

	# 62 particlesystem (forward slash and backslash)
	var psys_blob := PackedByteArray()
	psys_blob.resize(12)
	psys_blob.encode_u32(0, 1000)
	psys_blob.encode_u32(4, 1)
	psys_blob.encode_u32(8, 12)
	psys_blob.append_array(_cstr("particlesystem"))
	var pad := PackedByteArray()
	pad.resize(8)
	psys_blob.append_array(pad)
	psys_blob.append_array(_cstr("data/particles/SteamVent.PSYS"))
	var psys := MeshDecoder.decode_node({"id": 62, "data": psys_blob})
	check_eq(psys, {"kind": "particles", "psys": "data/particles/SteamVent.PSYS"}, "62 particles")

	var psys2_blob := PackedByteArray()
	psys2_blob.resize(12)
	psys2_blob.encode_u32(0, 1000)
	psys2_blob.encode_u32(4, 1)
	psys2_blob.encode_u32(8, 12)
	psys2_blob.append_array(_cstr("particlesystem"))
	psys2_blob.append_array(_cstr("data\\particles\\Bubbles.psys"))
	check_eq(MeshDecoder.decode_node({"id": 62, "data": psys2_blob}),
			{"kind": "particles", "psys": "data\\particles\\Bubbles.psys"}, "62 particles backslash")

	# 62 sound with 2 entries
	var wav0 := _cstr("data\\sounds\\general\\chickens_0.wav")
	var wav1 := _cstr("data\\sounds\\general\\chickens_1.wav")
	var snd_blob := PackedByteArray()
	snd_blob.resize(89 + 24)
	snd_blob.encode_u32(0, 1000)
	snd_blob.encode_u32(4, 1)
	snd_blob.encode_u32(8, 12)
	var sub_bytes := _cstr("sound")
	for i in sub_bytes.size():
		snd_blob[12 + i] = sub_bytes[i]
	snd_blob.encode_u32(18, 1001)
	snd_blob.encode_float(54, 85.0)  # max_distance
	snd_blob.encode_float(58, 25.0)  # min_distance
	snd_blob.encode_u32(80, 2)       # count
	snd_blob[84] = 1                 # random
	snd_blob.encode_float(85, 3.0)   # sum of weights
	var off0 := (89 + 24) - 18
	var off1 := off0 + wav0.size()
	snd_blob.encode_u32(89, off0)
	snd_blob.encode_float(93, 1.0)
	snd_blob.encode_float(97, 30.0)
	snd_blob.encode_u32(101, off1)
	snd_blob.encode_float(105, 2.0)
	snd_blob.encode_float(109, 45.0)
	snd_blob.append_array(wav0)
	snd_blob.append_array(wav1)
	var snd := MeshDecoder.decode_node({"id": 62, "data": snd_blob})
	check_eq(snd.get("kind"), "sound", "62 sound kind")
	check_eq(snd.get("mode"), "random", "62 sound mode random")
	check(absf(float(snd.get("max_distance", -1.0)) - 85.0) < 1e-5, "62 sound max_distance")
	check(absf(float(snd.get("min_distance", -1.0)) - 25.0) < 1e-5, "62 sound min_distance")
	var entries: Array = snd.get("entries", [])
	check_eq(entries.size(), 2, "62 sound entry count")
	if entries.size() == 2:
		check_eq(entries[0]["wav"], "data\\sounds\\general\\chickens_0.wav", "sound entry 0 wav")
		check(absf(float(entries[0]["weight"]) - 1.0) < 1e-5, "sound entry 0 weight")
		check(absf(float(entries[0]["delay"]) - 30.0) < 1e-5, "sound entry 0 delay")
		check_eq(entries[1]["wav"], "data\\sounds\\general\\chickens_1.wav", "sound entry 1 wav")
		check(absf(float(entries[1]["weight"]) - 2.0) < 1e-5, "sound entry 1 weight")
		check(absf(float(entries[1]["delay"]) - 45.0) < 1e-5, "sound entry 1 delay")

	# Mode 0 -> loop
	snd_blob[84] = 0
	var snd_loop := MeshDecoder.decode_node({"id": 62, "data": snd_blob})
	check_eq(snd_loop.get("mode"), "loop", "62 sound mode loop")

	# Undecoded types return {} without errors
	check_eq(MeshDecoder.decode_node({"id": 0, "data": PackedByteArray()}), {}, "id 0 undecoded")
	check_eq(MeshDecoder.decode_node({"id": 50002, "data": PackedByteArray([1, 2, 3, 4])}), {}, "id 50002 undecoded")
	check_eq(MeshDecoder.decode_node({"id": 63, "data": PackedByteArray()}), {}, "id 63 undecoded")
	var other62 := PackedByteArray()
	other62.resize(16)
	other62.encode_u32(0, 1000)
	other62.encode_u32(4, 2)
	other62.encode_u32(8, 16)
	other62.encode_u32(12, 123)
	check_eq(MeshDecoder.decode_node({"id": 62, "data": other62}), {}, "id 62 count=2 undecoded")


func _check_float_array(actual: Array, expected: Array, label: String, eps: float = 1e-5) -> void:
	check_eq(actual.size(), expected.size(), label + " size")
	if actual.size() != expected.size():
		return
	for i in actual.size():
		var a := float(actual[i])
		var b := float(expected[i])
		check(absf(a - b) <= eps, "%s[%d]: %s vs %s" % [label, i, str(a), str(b)])


func _collect_mesh_relpaths(root: String, sub: String, out: PackedStringArray) -> void:
	var dir_path := root if sub.is_empty() else root.path_join(sub)
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	var subs := dir.get_directories()
	subs.sort()
	var files := dir.get_files()
	files.sort()
	for fname in files:
		if fname.to_lower().ends_with(".mesh"):
			out.append(fname if sub.is_empty() else sub.path_join(fname))
	for s in subs:
		_collect_mesh_relpaths(root, s if sub.is_empty() else sub.path_join(s), out)


func test_all_nodes_match_python() -> void:
	var root := TestCase.st_data()
	if root == "":
		skip("ST_DATA is not set")
		return
	var t0 := Time.get_ticks_usec()
	var repo := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	var script := repo.path_join("tools/mesh2obj.py")
	var output: Array = []
	var code := OS.execute("python3", ["-I", script, "--nodes", root], output)
	check_eq(code, 0, "mesh2obj.py --nodes failed")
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
			check(false, "invalid JSON line from --nodes: %s" % line.left(120))
			continue
		var row := parsed as Dictionary
		var rel := String(row["source"])
		if not py_by_file.has(rel):
			py_by_file[rel] = []
		(py_by_file[rel] as Array).append(row)

	var mesh_files := PackedStringArray()
	_collect_mesh_relpaths(root, "", mesh_files)
	check_eq(mesh_files.size(), 306, "found all 306 .mesh files")

	var total_nodes := 0
	for rel in mesh_files:
		var meshes := MeshDecoder.parse_all(FileAccess.get_file_as_bytes(root.path_join(rel)))
		var gd_nodes := MeshDecoder.decoded_nodes(meshes)
		var py_nodes: Array = py_by_file.get(rel, [])
		check_eq(gd_nodes.size(), py_nodes.size(), "%s decoded node count" % rel)
		if gd_nodes.size() != py_nodes.size():
			continue
		for i in gd_nodes.size():
			total_nodes += 1
			var g := gd_nodes[i]
			var p: Dictionary = py_nodes[i]
			var label := "%s node[%d]" % [rel, i]
			check_eq(int(g["mesh"]), int(p["mesh"]), label + " mesh")
			check_eq(int(g["id"]), int(p["id"]), label + " id")
			check_eq(String(g["kind"]), String(p["kind"]), label + " kind")
			_check_float_array(g["world"] as Array, p["world"] as Array, label + " world")
			match String(p["kind"]):
				"xref":
					check_eq(String(g["file"]), String(p["file"]), label + " file")
					check_eq(String(g["name"]), String(p["name"]), label + " name")
				"area":
					check_eq(String(g["name"]), String(p["name"]), label + " name")
					_check_float_array(g["min"] as Array, p["min"] as Array, label + " min")
					_check_float_array(g["max"] as Array, p["max"] as Array, label + " max")
				"point":
					check_eq(String(g["text"]), String(p["text"]), label + " text")
				"particles":
					check_eq(String(g["psys"]), String(p["psys"]), label + " psys")
				"sound":
					check_eq(String(g["mode"]), String(p["mode"]), label + " mode")
					check(absf(float(g["max_distance"]) - float(p["max_distance"])) <= 1e-4, label + " max_distance")
					check(absf(float(g["min_distance"]) - float(p["min_distance"])) <= 1e-4, label + " min_distance")
					var ge: Array = g["entries"]
					var pe: Array = p["entries"]
					check_eq(ge.size(), pe.size(), label + " entries size")
					if ge.size() == pe.size():
						for k in ge.size():
							var gitem: Dictionary = ge[k]
							var pitem: Dictionary = pe[k]
							check_eq(String(gitem["wav"]), String(pitem["wav"]), "%s entry[%d] wav" % [label, k])
							check(absf(float(gitem["weight"]) - float(pitem["weight"])) <= 1e-5,
									"%s entry[%d] weight" % [label, k])
							check(absf(float(gitem["delay"]) - float(pitem["delay"])) <= 1e-5,
									"%s entry[%d] delay" % [label, k])

	var elapsed_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("MeshDecoder matched %d decoded nodes across %d files in %.1f ms" % [total_nodes, mesh_files.size(), elapsed_ms])
