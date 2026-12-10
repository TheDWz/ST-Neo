extends TestCase
## Unit tests and ST_IMPORT integration tests for Catalog, OrbitCamera, and the viewer scene.

const _VIEWER_SCENE_PATH := "res://scenes/viewer/viewer.tscn"
const _VIEWER_SCRIPT := preload("res://scenes/viewer/viewer.gd")


static func _tmp_dir(name: String) -> String:
	return TestCase.tmp_dir().path_join(name)


static func _write_text(path: String, text: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true


static func _save_box_glb(path: String, part_names: PackedStringArray) -> Error:
	var dir_err := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if dir_err != OK:
		return dir_err
	var root := Node3D.new()
	root.name = "Model"
	for i in part_names.size():
		var mi := MeshInstance3D.new()
		mi.name = part_names[i]
		var box := BoxMesh.new()
		box.size = Vector3(2.0, 2.0, 2.0)
		mi.mesh = box
		mi.position = Vector3(float(i) * 3.0, 1.0, 0.0)
		root.add_child(mi)
	var err := MeshBuilder.save_glb(root, path)
	root.free()
	return err


static func _count_glbs(dir_path: String) -> int:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return 0
	var count := 0
	for fname in dir.get_files():
		if fname.to_lower().ends_with(".glb"):
			count += 1
	for sub in dir.get_directories():
		count += _count_glbs(dir_path.path_join(sub))
	return count


static func _count_tree_items(item: TreeItem) -> int:
	if item == null:
		return 0
	var count := 0
	var child := item.get_first_child()
	while child != null:
		count += 1 + _count_tree_items(child)
		child = child.get_next()
	return count


func test_default_visible_rules() -> void:
	check(not _VIEWER_SCRIPT.default_visible("Stuff_LOD1,pixels=800"), "LOD1 hidden")
	check(not _VIEWER_SCRIPT.default_visible("JOINT_OakExtraLargeTrunkDead"), "Dead hidden")
	check(_VIEWER_SCRIPT.default_visible("Scene Root"), "Scene Root visible")
	check(_VIEWER_SCRIPT.default_visible("JOINT_WHEEL"), "JOINT_WHEEL visible")
	check(not _VIEWER_SCRIPT.default_visible("JOINT_OakExtraLargeTrunkFilthty"), "misspelt Filthty hidden")
	check(not _VIEWER_SCRIPT.default_visible("Wall_Dirty"), "Dirty hidden")
	check(not _VIEWER_SCRIPT.default_visible("Floor_Filthy"), "Filthy hidden")
	check(_VIEWER_SCRIPT.default_visible("Building_LOD0"), "LOD0 visible")
	check(not _VIEWER_SCRIPT.default_visible("Part_lod3"), "lowercase lod3 hidden")


func test_synthetic_catalog_and_viewer() -> void:
	var synth_dir := _tmp_dir("viewer_synth")
	ImportJob.remove_dir_recursive(synth_dir)

	var academic_ini := [
		["Art_Large", [
			["MeshExterior", "Data\\Buildings\\Academic\\Art\\Large\\Art_Large_Exterior.mesh"],
			["FriendlyName", "Deluxe_Art_Name"],
			["Cost", "16000"],
			["SpriteNameOfRender", "WrongSprite"],
			["SpriteNameOfRender", "Art_Large"],
			["SpriteNameOfRender", ""],
		]],
	]
	var trees_ini := [
		["Tree1", [
			["Mesh", "data\\buildings\\decorative\\trees\\Oak\\Green_Large.MESH"],
			["FriendlyName", "Huge Green Oak"],
			["Cost", "30"],
		]],
	]
	var friendly_names := {
		"strings": {
			"Deluxe_Art_Name": "Deluxe Art",
		},
	}

	check(_write_text(synth_dir.path_join("buildings/academic.json"), JSON.stringify(academic_ini)),
		"write academic.json")
	check(_write_text(synth_dir.path_join("buildings/decorative/trees.json"), JSON.stringify(trees_ini)),
		"write trees.json")
	check(_write_text(synth_dir.path_join("ui/building_friendly_name_text.json"), JSON.stringify(friendly_names)),
		"write friendly names json")

	var art_glb := synth_dir.path_join("buildings/academic/art/large/art_large_exterior.glb")
	var tree_glb := synth_dir.path_join("buildings/decorative/trees/oak/green_large.glb")

	# Before creating tree_glb, missing_meshes() must report it.
	check_eq(_save_box_glb(art_glb, PackedStringArray(["MainBody", "Stuff_LOD1"])), OK, "save art glb")
	var missing_before := Catalog.missing_meshes(synth_dir)
	check_eq(missing_before, PackedStringArray(["buildings/decorative/trees/oak/green_large.glb"]),
		"missing_meshes detects missing decorative glb")

	check_eq(_save_box_glb(tree_glb, PackedStringArray(["Canopy", "JOINT_OakExtraLargeTrunkDead"])), OK,
		"save tree glb")
	check_eq(Catalog.missing_meshes(synth_dir).size(), 0, "missing_meshes empty when all present")

	var entries := Catalog.scan(synth_dir)
	check_eq(entries.size(), 2, "scan finds 2 glbs")
	if entries.size() == 2:
		check_eq(entries[0]["glb"], art_glb, "entry 0 path")
		check_eq(entries[0]["group"], "buildings/academic", "entry 0 group")
		check_eq(entries[0]["title"], "Deluxe Art", "entry 0 friendly title")
		check_eq(entries[0]["cost"], 16000, "entry 0 cost")
		check_eq(entries[0]["sprite"], "Art_Large", "entry 0 sprite")
		check_eq(entries[0]["section"], "Art_Large", "entry 0 section")

		check_eq(entries[1]["glb"], tree_glb, "entry 1 path")
		check_eq(entries[1]["group"], "buildings/decorative", "entry 1 group")
		check_eq(entries[1]["title"], "Huge Green Oak", "entry 1 title")
		check_eq(entries[1]["cost"], 30, "entry 1 cost")
		check_eq(entries[1]["sprite"], "", "entry 1 sprite")
		check_eq(entries[1]["section"], "Tree1", "entry 1 section")

	var packed: PackedScene = load(_VIEWER_SCENE_PATH)
	check(packed != null, "viewer.tscn loads")
	if packed != null:
		var viewer := packed.instantiate()
		viewer.call("set_import_dir", synth_dir)

		check(bool(viewer.call("select_glb", art_glb)), "select art glb in viewer")
		check(viewer.call("get_current_model") != null, "model loaded")
		var parts_tree: Tree = viewer.get_node("Tabs/Models/Parts")
		var part_count := _count_tree_items(parts_tree.get_root())
		check(part_count >= 2, "Parts tree is non-empty (%d items)" % part_count)

		viewer.free()

	ImportJob.remove_dir_recursive(synth_dir)


func test_real_import_catalog_and_art_large() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var glb_count := _count_glbs(imp_dir)
	var entries := Catalog.scan(imp_dir)
	check_eq(glb_count, 306, "ST_IMPORT has 306 glb files")
	check_eq(entries.size(), glb_count, "Catalog.scan returns one entry per .glb")

	var missing := Catalog.missing_meshes(imp_dir)
	check(missing.is_empty(), "missing_meshes() must be empty, missing: %s" % ", ".join(missing))

	var packed: PackedScene = load(_VIEWER_SCENE_PATH)
	check(packed != null, "viewer.tscn loads")
	if packed != null:
		var viewer := packed.instantiate()
		viewer.call("set_import_dir", imp_dir)

		var ok := bool(viewer.call("select_glb", "buildings/academic/art/large/art_large_exterior.glb"))
		check(ok, "select art_large_exterior.glb")
		check(viewer.call("get_current_model") != null, "art_large_exterior model loaded")
		var parts_tree: Tree = viewer.get_node("Tabs/Models/Parts")
		check(_count_tree_items(parts_tree.get_root()) > 0, "art_large_exterior Parts tree non-empty")
		var sprite: TextureRect = viewer.get_node("Tabs/Models/InfoRow/SpriteRect")
		check(sprite.visible and sprite.texture != null, "original build-menu render shown")
		var audio_tree: Tree = viewer.get_node("Tabs/Audio/MarginContainer/VBoxContainer/Tree")
		check(_count_tree_items(audio_tree.get_root()) > 1000, "audio tab lists the imported sounds")

		viewer.free()
