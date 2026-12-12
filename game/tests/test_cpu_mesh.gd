extends TestCase
## CpuMesh and CpuTexture (the import's GPU-free resources) must survive GLTFDocument export and reload.


func test_cpu_mesh_and_texture_round_trip_through_glb() -> void:
	var img := Image.create(4, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 0, 0, 0.5))
	var tex := CpuTexture.from_image(img)
	check_eq(tex.get_size(), Vector2(4, 2), "CpuTexture size")
	check(tex.has_alpha(), "CpuTexture alpha from the image")

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1)])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var mesh := CpuMesh.new()
	mesh.add_surface(arrays, mat, 0)
	check_eq(mesh.get_surface_count(), 1, "CpuMesh surface count")

	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.name = "Quad"
	root.add_child(mi)
	var path := TestCase.tmp_dir().path_join("cpu_mesh.glb")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	check_eq(MeshBuilder.save_glb(root, path), OK, "save CpuMesh scene")
	root.free()

	var loaded := MeshBuilder.load_glb(path)
	DirAccess.remove_absolute(path)
	check(loaded != null, "load CpuMesh glb")
	if loaded == null:
		return
	var back := loaded.find_child("Quad", true, false) as MeshInstance3D
	check(back != null and back.mesh.get_surface_count() == 1, "one surface came back")
	if back != null and back.mesh.get_surface_count() == 1:
		var out := back.mesh.surface_get_arrays(0)
		check_eq((out[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), 3, "vertex count")
		check_eq((out[Mesh.ARRAY_INDEX] as PackedInt32Array).size(), 3, "index count")
		var back_mat := back.mesh.surface_get_material(0) as BaseMaterial3D
		check(back_mat != null and back_mat.albedo_texture != null, "albedo texture came back")
		if back_mat != null and back_mat.albedo_texture != null:
			check_eq(back_mat.albedo_texture.get_size(), Vector2(4, 2), "albedo texture size")
	loaded.free()
