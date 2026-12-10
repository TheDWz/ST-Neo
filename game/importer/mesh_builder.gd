class_name MeshBuilder
## Builds a Godot Node3D hierarchy of MeshInstance3D nodes from decoded MeshDecoder data,
## and exports scenes to .glb via GLTFDocument.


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

static func _to_godot(v: Vector3) -> Vector3:
	return Vector3(v.x, v.z, -v.y)


## Converts a file-space 3x4 row-vector affine matrix (Z-up) to a Godot Transform3D (Y-up).
static func local_to_transform(local: PackedFloat32Array) -> Transform3D:
	var r_t := Basis(
		Vector3(local[0], local[1], local[2]),
		Vector3(local[3], local[4], local[5]),
		Vector3(local[6], local[7], local[8]),
	)
	var t := Vector3(local[9], local[10], local[11])
	return Transform3D(_TO_GODOT_BASIS * r_t * _FROM_GODOT_BASIS, _TO_GODOT_BASIS * t)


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
			mat.resource_name = BLEND_PREFIX + blend  # glTF has no mul/add blend: load_glb restores it by name (the exporter may append digits)
			return mat
		if _texture_has_alpha(tex, alpha_cache):
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			mat.alpha_scissor_threshold = 0.5
	if lm_page >= 0 and lm_page < lightmaps.size() and lightmaps[lm_page] != null:
		mat.detail_enabled = true
		mat.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
		mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		mat.detail_albedo = lightmaps[lm_page]
	return mat


static func _build_array_mesh(m: Dictionary, textures: Array[Texture2D],
		lightmaps: Array[Texture2D], mat_cache: Dictionary, alpha_cache: Dictionary) -> ArrayMesh:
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

	var array_mesh := ArrayMesh.new()
	var has_uvs := not uvs.is_empty()

	for key: Vector2i in groups:
		var tris: Array = groups[key]
		var lit := key.y >= 0 and key.y < lightmaps.size() and lightmaps[key.y] != null
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var uv1s := PackedVector2Array()
		var colors := PackedColorArray()
		var uv2s := PackedVector2Array()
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
		arrays[Mesh.ARRAY_INDEX] = surf_indices
		array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var surf_idx := array_mesh.get_surface_count() - 1
		if not mat_cache.has(key):
			mat_cache[key] = _make_material(key.x, key.y, textures, lightmaps, alpha_cache)
		array_mesh.surface_set_material(surf_idx, mat_cache[key])

	return array_mesh


## Builds a nested Node3D hierarchy from decoded meshes (frame 0 only).
## Every mesh gets one node: MeshInstance3D when ntri > 0, Node3D otherwise.
static func build(meshes: Array[Dictionary], textures: Array[Texture2D],
		lightmaps: Array[Texture2D]) -> Node3D:
	var root := Node3D.new()
	var built: Array[Node3D] = []
	built.resize(meshes.size())
	var used_names := {}
	var mat_cache := {}
	var alpha_cache := {}
	for i in meshes.size():
		var m := meshes[i]
		var raw_name: String = m["name"]
		var comma := raw_name.find(",")
		var base_name := raw_name.substr(0, comma) if comma >= 0 else raw_name
		var node_name := base_name
		if used_names.has(node_name):
			node_name = "%s_%d" % [base_name, i]
		used_names[node_name] = true

		var node: Node3D
		if (m["ntri"] as int) > 0:
			var mi := MeshInstance3D.new()
			mi.mesh = _build_array_mesh(m, textures, lightmaps, mat_cache, alpha_cache)
			node = mi
		else:
			node = Node3D.new()
		node.name = node_name
		node.transform = local_to_transform(m["local"])
		built[i] = node

		var parent_idx: int = m["parent"]
		var parent_node: Node3D = root if parent_idx < 0 else built[parent_idx]
		parent_node.add_child(node)
	return root


## Loads a .glb written by save_glb, restoring what glTF cannot store. Null on failure.
static func load_glb(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		return null
	var scene := doc.generate_scene(state) as Node3D
	if scene == null:
		return null
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		for s in mesh.get_surface_count():
			var mat := mesh.surface_get_material(s) as BaseMaterial3D
			if mat == null or not mat.resource_name.begins_with(BLEND_PREFIX):
				continue
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_MUL if mat.resource_name.trim_prefix(BLEND_PREFIX).begins_with("mul") else BaseMaterial3D.BLEND_MODE_ADD
			mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.vertex_color_use_as_albedo = false
	return scene


## Exports a Node3D scene to a .glb file using GLTFDocument.
static func save_glb(root: Node3D, path: String) -> Error:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	if err != OK:
		return err
	return doc.write_to_filesystem(state, path)
