extends SceneTree
## Builds the example content mod's model (mods/examples/example-content): a small original robotics lab made of
## boxes, written as a plain .glb. Run: godot --headless --path game -s res://tools/make_example_models.gd


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	return m


func _box(root: Node3D, size: Vector3, at: Vector3, color: Color, name: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _mat(color)
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.position = at
	root.add_child(mi)
	mi.owner = root


func _initialize() -> void:
	var root := Node3D.new()
	root.name = "RoboticsLab"
	_box(root, Vector3(6.0, 3.2, 5.0), Vector3(0, 1.6, 0), Color(0.82, 0.84, 0.88), "Walls")
	_box(root, Vector3(6.4, 0.3, 5.4), Vector3(0, 3.35, 0), Color(0.25, 0.3, 0.38), "Roof")
	_box(root, Vector3(1.4, 2.2, 0.1), Vector3(0, 1.1, 2.52), Color(0.95, 0.6, 0.15), "Door")
	for x in [-2.0, 2.0]:
		_box(root, Vector3(1.4, 1.0, 0.08), Vector3(x, 1.9, 2.52), Color(0.4, 0.75, 0.95), "Window")
	_box(root, Vector3(0.5, 1.6, 0.5), Vector3(2.2, 4.3, -1.5), Color(0.6, 0.62, 0.66), "Antenna")
	_box(root, Vector3(1.2, 1.2, 1.2), Vector3(-1.8, 4.1, -1.2), Color(0.95, 0.6, 0.15), "RobotHead")
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	doc.append_from_scene(root, state)
	var out := ProjectSettings.globalize_path("res://").path_join(
			"../mods/examples/example-content/content/mods/example/robotics_lab.glb").simplify_path()
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var err := doc.write_to_filesystem(state, out)
	print("wrote ", out, " ", error_string(err))
	root.free()
	quit(0 if err == OK else 1)
