class_name MeshBuilder
## Builds a Godot Node3D hierarchy of MeshInstance3D nodes, Skeleton3D/Skin rigs, and
## AnimationPlayer clips (MeshAnimations) from decoded MeshDecoder data, and exports/loads scenes via GLTFDocument.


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
const ALPHA_NONE := 0
const ALPHA_CUTOUT := 1
const ALPHA_SOFT := 2
## A pixel is part-transparent when its alpha is strictly between these.
const _SOFT_ALPHA_MIN := 15
const _SOFT_ALPHA_MAX := 240


static func to_godot(v: Vector3) -> Vector3:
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


## How a texture uses alpha: ALPHA_NONE, ALPHA_CUTOUT (hard edges, drawn with a scissor) or ALPHA_SOFT (most pixels
## part-transparent, such as the light falling through classroom windows: the original blends these, and a scissor
## would draw them solid). Cached by texture.
static func _texture_alpha(tex: Texture2D, cache: Dictionary) -> int:
	var id := tex.get_instance_id()
	if cache.has(id):
		return cache[id]
	var img := tex.get_image()
	if img != null and img.is_compressed():
		img = img.duplicate() as Image
		if img.decompress() != OK:
			img = null
	var kind := ALPHA_NONE
	if img != null and img.detect_alpha() != Image.ALPHA_NONE:
		var soft := 0
		for y in img.get_height():
			for x in img.get_width():
				var a := img.get_pixel(x, y).a8
				if a > _SOFT_ALPHA_MIN and a < _SOFT_ALPHA_MAX:
					soft += 1
		kind = ALPHA_SOFT if soft * 2 >= img.get_width() * img.get_height() else ALPHA_CUTOUT
	cache[id] = kind
	return kind


## A layer drawn over what is below it ("mul" or "add"): texture only, no lighting. Additive layers (light beams, glows)
## are weighted by the texture's alpha, which is mostly low: without it they add their full colour and look solid.
static func _set_blend(mat: BaseMaterial3D, blend: String) -> void:
	mat.vertex_color_use_as_albedo = false
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MUL if blend == "mul" else BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if blend == "mul" else BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED


static func _make_material(mat_id: int, lm_page: int, textures: Array[Texture2D],
		lightmaps: Array[Texture2D], alpha_cache: Dictionary) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if mat_id >= 0 and mat_id < textures.size() and textures[mat_id] != null:
		var tex := textures[mat_id]
		mat.albedo_texture = tex
		var blend: String = tex.get_meta("blend", "")
		if not blend.is_empty():
			_set_blend(mat, blend)
			# glTF has no mul/add blend: load_glb restores it by name (the exporter may append digits)
			mat.resource_name = BLEND_PREFIX + blend
			return mat
		match _texture_alpha(tex, alpha_cache):
			ALPHA_CUTOUT:
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				mat.alpha_scissor_threshold = 0.5
			ALPHA_SOFT:
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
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
			smooth_normals[s] = to_godot(acc.normalized())
	else:
		tri_normals_godot.resize(ntri)
		for t in ntri:
			tri_normals_godot[t] = to_godot(tri_normals[t])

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
					verts.append(to_godot(positions[v_idx]))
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

	MeshAnimations.build(root, meshes, built, skel, unique_bone_names, bone_track_map)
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
			_set_blend(mat, "mul" if mat.resource_name.trim_prefix(BLEND_PREFIX).begins_with("mul") else "add")
	_hide_lods(scene)
	MeshAnimations.restore(scene)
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
