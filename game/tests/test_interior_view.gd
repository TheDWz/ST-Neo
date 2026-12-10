extends TestCase
## Tests for InteriorView: synthetic fallback framing, type-107 camera parsing/cycling/zoom,
## occupant placement hook, and data verification over every imported interior building.

const _INTERIOR_VIEW_SCENE_PATH := "res://scenes/interior/interior_view.tscn"


func _make_box_glb(path: String) -> bool:
	var root := Node3D.new()
	root.name = "Room"
	var mi := MeshInstance3D.new()
	mi.name = "Walls"
	var box := BoxMesh.new()
	box.size = Vector3(10.0, 4.0, 8.0)
	mi.mesh = box
	mi.position = Vector3(5.0, 2.0, -4.0)
	root.add_child(mi)
	var err := MeshBuilder.save_glb(root, path)
	root.free()
	return err == OK


func test_synthetic_fallback_cameras_and_occupants() -> void:
	var dir := TestCase.tmp_dir().path_join("interior_view_synth")
	DirAccess.make_dir_recursive_absolute(dir)
	var glb_path := dir.path_join("room_interior.glb")
	check(_make_box_glb(glb_path), "synthetic room glb saved")

	var packed: PackedScene = load(_INTERIOR_VIEW_SCENE_PATH)
	check(packed != null, "interior_view.tscn loads")
	if packed == null:
		ImportJob.remove_dir_recursive(dir)
		return

	var view := packed.instantiate() as InteriorView
	check(view != null, "InteriorView instantiates")
	if view == null:
		ImportJob.remove_dir_recursive(dir)
		return

	# 1. Without .nodes.json: fallback corner camera frames the room AABB.
	check(view.open_glb(glb_path, "Test Room"), "open_glb succeeds without sidecar")
	check_eq(view.get_camera_count(), 1, "fallback creates 1 camera")
	var aabb := view.get_room_aabb()
	check(aabb.size.length_squared() > 1.0, "room AABB is non-empty")
	check(view.is_room_in_frustum(), "room AABB is inside fallback camera frustum")

	var fov_before := view.get_camera().fov
	view.zoom_in()
	check(view.get_camera().fov < fov_before, "zoom_in narrows FOV")
	view.zoom_out()
	check(absf(view.get_camera().fov - fov_before) < 0.01, "zoom_out restores FOV")

	var closed_count := [0]
	view.closed.connect(func() -> void: closed_count[0] += 1)
	var back_btn := view.get_node("MarginContainer/VBoxContainer/TopBar/BackButton") as Button
	back_btn.pressed.emit()
	check_eq(closed_count[0], 1, "BackButton emits closed signal")

	# 2. With .nodes.json containing two type-107 cameras (out of order) + one action point.
	# File-space room is x in [0,10], y in [0,8], z in [0,4] -> Godot x in [0,10], y in [0,4], z in [-8,0].
	var nodes_path := glb_path.get_basename() + ".nodes.json"
	var nodes_data := [
		{
			"id": 107,
			"kind": "sun",
			"mesh": 0,
			"params": [2, 1.2870022, 1.0, 1000.0],
			"world": [
				0.7071, 0.7071, 0.0,
				-0.7071, 0.7071, 0.0,
				0.0, 0.0, 1.0,
				0.5, 0.5, 3.0,
			],
		},
		{
			"id": 107,
			"kind": "sun",
			"mesh": 0,
			"params": [1, 1.1426749, 1.0, 1000.0],
			"world": [
				-0.7071, -0.7071, 0.0,
				0.7071, -0.7071, 0.0,
				0.0, 0.0, 1.0,
				9.5, 7.5, 3.0,
			],
		},
		{
			"id": 50000,
			"kind": "point",
			"mesh": 0,
			"text": "ActionPoint\nIniFile = Data\\Buildings\\ActionPoints\\Test\\Seat.ini\nUsePosition = Seat01",
			"world": [
				1.0, 0.0, 0.0,
				0.0, 1.0, 0.0,
				0.0, 0.0, 1.0,
				5.0, 4.0, 0.0,
			],
		},
	]
	var f := FileAccess.open(nodes_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(nodes_data))
	f.close()

	check(view.open_glb(glb_path, "With Cameras"), "open_glb succeeds with sidecar")
	check_eq(view.get_camera_count(), 2, "parses both type-107 camera nodes")
	check_eq(view.get_camera_index(), 0, "starts on sorted camera 0 (id 1)")
	check(view.get_camera().transform.origin.distance_to(Vector3(9.5, 3.0, -7.5)) < 0.05,
			"camera 0 uses id=1 position")
	check(view.is_room_in_frustum(), "camera 0 sees room")

	view.next_camera()
	check_eq(view.get_camera_index(), 1, "next_camera advances to camera 1 (id 2)")
	check(view.get_camera().transform.origin.distance_to(Vector3(0.5, 3.0, -0.5)) < 0.05,
			"camera 1 uses id=2 position")
	check(view.is_room_in_frustum(), "camera 1 sees room")

	view.prev_camera()
	check_eq(view.get_camera_index(), 0, "prev_camera wraps back to camera 0")

	var pts := view.get_action_points()
	check_eq(pts.size(), 1, "reads action points from sidecar")
	if not pts.is_empty():
		var occ := Node3D.new()
		occ.name = "TestStudent"
		view.set_occupants([{"node": occ, "point": pts[0]}])
		check_eq(view.get_occupants_root().get_child_count(), 1, "set_occupants adds node under OccupantsRoot")
		check(occ.transform.origin.distance_to(Vector3(5.0, 0.0, -4.0)) < 0.05,
				"occupant placed at action point transform")
		view.clear_occupants()
		check_eq(view.get_occupants_root().get_child_count(), 0, "clear_occupants removes all occupants")

	view.free()
	ImportJob.remove_dir_recursive(dir)


func test_synthetic_compact_mode_and_named_points() -> void:
	var dir := TestCase.tmp_dir().path_join("interior_view_compact")
	DirAccess.make_dir_recursive_absolute(dir)
	var glb_path := dir.path_join("room_interior.glb")
	check(_make_box_glb(glb_path), "synthetic room glb saved")

	var nodes_path := glb_path.get_basename() + ".nodes.json"
	var nodes_data := [
		{
			"id": 50000,
			"kind": "point",
			"mesh": 0,
			"text": "ActionPoint\nIniFile = Data\\Buildings\\ActionPoints\\Test\\Seat.ini\nUsePosition = Seat01",
			"world": [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 5.0, 4.0, 0.0],
		},
		{
			"id": 50000,
			"kind": "point",
			"mesh": 0,
			"text": "Seat01",
			"world": [0.0, 1.0, 0.0, -1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 4.5, 4.2, 0.5],
		},
		{
			"id": 50000,
			"kind": "point",
			"mesh": 0,
			"text": "GridEntrance",
			"world": [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0],
		},
	]
	var f := FileAccess.open(nodes_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(nodes_data))
	f.close()

	var named := InteriorOccupants.read_named_points(nodes_path)
	check_eq(named.size(), 1, "read_named_points reads Seat01 and skips ActionPoint/GridEntrance")
	check(named.has("seat01"), "read_named_points lower-cases point key")
	if named.has("seat01"):
		var xf := named["seat01"] as Transform3D
		check(xf.origin.distance_to(Vector3(4.5, 0.5, -4.2)) < 0.05, "named point transform converted to Godot space")

	var packed: PackedScene = load(_INTERIOR_VIEW_SCENE_PATH)
	var view := packed.instantiate() as InteriorView
	check(view != null, "InteriorView instantiates")
	if view != null:
		var top_bar := view.get_node("MarginContainer/VBoxContainer/TopBar") as Control
		view.set_compact_mode(true)
		check(view.is_compact_mode(), "compact mode enabled")
		check(not top_bar.visible, "TopBar hidden in compact mode")
		check_eq(view.get_viewport_node().render_target_update_mode, SubViewport.UPDATE_DISABLED,
				"empty InteriorView disables SubViewport updates")
		check(view.open_glb(glb_path, "Compact Room"), "open_glb succeeds in compact mode")
		check_eq(view.get_viewport_node().render_target_update_mode, SubViewport.UPDATE_ALWAYS,
				"open InteriorView enables SubViewport updates")
		view.clear()
		check_eq(view.get_viewport_node().render_target_update_mode, SubViewport.UPDATE_DISABLED,
				"clear() disables SubViewport updates")
		view.set_compact_mode(false)
		check(not view.is_compact_mode(), "compact mode disabled")
		check(top_bar.visible, "TopBar visible outside compact mode")
		view.free()

	ImportJob.remove_dir_recursive(dir)


func test_all_imported_interiors_open_and_frame_room() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var catalog := BuildingCatalog.load_from(imp_dir)
	var packed: PackedScene = load(_INTERIOR_VIEW_SCENE_PATH)
	check(packed != null, "interior_view.tscn loads")
	if packed == null:
		return

	var view := packed.instantiate() as InteriorView
	check(view != null, "InteriorView instantiates")
	if view == null:
		return

	var interior_count := 0
	for def in catalog.all():
		if def.mesh_interior.is_empty():
			continue
		interior_count += 1
		check(InteriorView.has_interior(imp_dir, def), "%s reports has_interior" % def.id)
		var ok := view.open_building(imp_dir, def)
		check(ok, "%s opens without error" % def.id)
		if not ok:
			continue
		var aabb := view.get_room_aabb()
		check(aabb.size.length_squared() > 1e-4, "%s room AABB is non-empty" % def.id)
		check(view.get_camera_count() >= 1, "%s has at least one camera" % def.id)
		for ci in view.get_camera_count():
			check(view.select_camera(ci), "%s selects camera %d" % [def.id, ci])
			check(view.is_room_in_frustum(), "%s camera %d sees room AABB" % [def.id, ci])

	check(interior_count >= 47, "tested all interior buildings (got %d)" % interior_count)

	# RollerCoaster has no mesh_interior but carries outdoor ride cameras on its exterior.
	var coaster := catalog.get_def("RollerCoaster")
	check(coaster != null, "RollerCoaster def exists")
	if coaster != null:
		check(InteriorView.has_interior(imp_dir, coaster), "RollerCoaster reports has_interior via exterior cameras")
		check(view.open_building(imp_dir, coaster), "RollerCoaster opens in InteriorView")
		check(view.get_camera_count() >= 1, "RollerCoaster has ride cameras")
		check(view.is_room_in_frustum(), "RollerCoaster camera sees ride")

	view.free()
