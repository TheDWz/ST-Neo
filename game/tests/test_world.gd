extends TestCase
## Unit tests for Scenario, GameCamera, World, and WorldView, plus ST_IMPORT integration tests.

const _WORLD_VIEW_SCENE_PATH := "res://scenes/world/world_view.tscn"


static func _approx(a: float, b: float, eps: float = 1e-4) -> bool:
	return absf(a - b) <= eps


static func _approx_color(a: Color, b: Color, eps: float = 1e-3) -> bool:
	return (absf(a.r - b.r) <= eps and absf(a.g - b.g) <= eps
			and absf(a.b - b.b) <= eps and absf(a.a - b.a) <= eps)


static func _write_text(path: String, text: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true


static func _save_box_glb(path: String, size: Vector3, offset: Vector3) -> Error:
	var dir_err := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if dir_err != OK:
		return dir_err
	var root := Node3D.new()
	root.name = "Root"
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.position = offset
	root.add_child(mi)
	var err := MeshBuilder.save_glb(root, path)
	root.free()
	return err


func test_scenario_parsing_synthetic() -> void:
	var dir := TestCase.tmp_dir().path_join("world_scenario_synth")
	ImportJob.remove_dir_recursive(dir)

	var levels_rows := [
		["General", [
			["NumLevels", "1"],
		]],
		["Level01", [
			["Name", "\"Sample Bay\""],
			["UniqueName", "Sample"],
			["ScenarioName", "\"data\\Scenario\\Sample.ini\""],
			["Description", "\"A test bay.\""],
		]],
	]
	var scenario_rows := [
		["ScenarioName", "\"Sample Bay\""],
		["ScenarioDescription", "\"A test bay.\""],
		["LightMultiplier", "0.9, 0.8, 0.7"],
		["NumTerrainMeshes", "2"],
		["TerrainMesh0", "\"data\\terrain\\Sample\\terrain.mesh\""],
		["TerrainMesh1", "data/terrain/Sample/sounds.mesh"],
		["SkyMesh", "data/terrain/sky.mesh"],
		["MinZoomFOV", "0.01f"],
		["MaxZoomFOV", "0.12f"],
		["fog", [
			["constantFog", "true"],
			["zeroVisibilityDistance", "50000.0f"],
			["farClipPlane", "1000.0f"],
			["fogStartElevation", "2.5f"],
			["fogEndElevation", "25.0f"],
			["insideFogColor", "40,50,60"],
			["outsideFogColor", "50,60,70"],
		]],
	]

	check(_write_text(dir.path_join("terrain/levels.json"), JSON.stringify(levels_rows)), "write levels.json")
	check(_write_text(dir.path_join("scenario/sample.json"), JSON.stringify(scenario_rows)), "write sample.json")

	var lvls := Scenario.levels(dir)
	check_eq(lvls.size(), 1, "levels() finds 1 level")
	if lvls.size() == 1:
		check_eq(lvls[0]["name"], "Sample Bay", "level name strips quotes")
		check_eq(lvls[0]["unique_name"], "Sample", "level unique_name")
		check_eq(lvls[0]["description"], "A test bay.", "level description strips quotes")
		check_eq(lvls[0]["scenario_path"], dir.path_join("scenario/sample.json"), "scenario_path mapped")

	var s := Scenario.load_settings(dir, "Sample")
	check(not s.is_empty(), "load_settings succeeds")
	if not s.is_empty():
		var expected_meshes := PackedStringArray([
			dir.path_join("terrain/sample/terrain.glb"),
			dir.path_join("terrain/sample/sounds.glb"),
		])
		check_eq(s["terrain_meshes"], expected_meshes, "terrain_meshes mapped and unquoted")
		check_eq(s["sky_mesh"], dir.path_join("terrain/sky.glb"), "sky_mesh mapped")
		check(_approx(float(s["min_fov"]), 0.01), "min_fov strips trailing f")
		check(_approx(float(s["max_fov"]), 0.12), "max_fov strips trailing f")
		check(_approx(float(s["far_clip"]), 1000.0), "far_clip strips trailing f")
		check(_approx(float(s["fog_start_elevation"]), 2.5), "fog_start_elevation")
		check(_approx(float(s["fog_end_elevation"]), 25.0), "fog_end_elevation")
		check(_approx_color(s["fog_color"], Color(50.0 / 255.0, 60.0 / 255.0, 70.0 / 255.0, 1.0)), "fog_color")
		check(_approx_color(s["light_multiplier"], Color(0.9, 0.8, 0.7, 1.0)), "light_multiplier")

	ImportJob.remove_dir_recursive(dir)


func test_scenario_missing_file_errors() -> void:
	expected_errors = 1
	var missing_dir := TestCase.tmp_dir().path_join("world_missing_scenario")
	var s := Scenario.load_settings(missing_dir, "DoesNotExist")
	check(s.is_empty(), "missing scenario returns empty dictionary")


func test_game_camera_zoom_rotate_pan() -> void:
	var cam := GameCamera.new()
	cam.min_fov = 0.009
	cam.max_fov = 0.09
	cam.zoom_fov = 0.05

	# Zoom clamps at both ends without engine errors (even when min_fov * scale < 1 deg).
	for _i in 40:
		cam.zoom_in()
	check(_approx(cam.zoom_fov, 0.009), "zoom_in clamps at min_fov (got %.5f)" % cam.zoom_fov)
	check(cam.fov >= 1.0, "Godot Camera3D.fov stays >= 1.0 (got %.3f)" % cam.fov)
	var min_height := cam.visible_height()

	for _i in 40:
		cam.zoom_out()
	check(_approx(cam.zoom_fov, 0.09), "zoom_out clamps at max_fov (got %.5f)" % cam.zoom_fov)
	var max_height := cam.visible_height()
	check(max_height > min_height * 5.0, "zooming out increases visible height")

	# 4 rotations return to the starting yaw (45 deg).
	check(_approx(cam.yaw_deg, 45.0), "yaw starts at 45 deg")
	for _i in 4:
		cam.rotate_left()
		cam.finish_rotation()
	check(_approx(cam.yaw_deg, 45.0), "4 left rotations return to 45 deg (got %.2f)" % cam.yaw_deg)

	for _i in 4:
		cam.rotate_right()
	cam.finish_rotation()
	check(_approx(cam.yaw_deg, 45.0), "4 right rotations return to 45 deg (got %.2f)" % cam.yaw_deg)

	# Panning scales with FOV and clamps to bounds.
	var box := AABB(Vector3(-20.0, 0.0, -30.0), Vector3(40.0, 10.0, 60.0))
	cam.bounds = box
	cam.focus(Vector3(0.0, 2.0, 0.0))

	cam.zoom_fov = 0.009
	cam.pan_step(Vector2(1.0, 0.0), 0.1)
	var step_zoomed_in := cam.target.distance_to(Vector3(0.0, 2.0, 0.0))

	cam.focus(Vector3(0.0, 2.0, 0.0))
	cam.zoom_fov = 0.09
	cam.pan_step(Vector2(1.0, 0.0), 0.1)
	var step_zoomed_out := cam.target.distance_to(Vector3(0.0, 2.0, 0.0))
	check(step_zoomed_out > step_zoomed_in * 5.0, "pan world distance scales with FOV")

	# Push far past every edge of bounds.
	for d in [Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0)]:
		cam.pan_step(d, 100.0)
		check(cam.target.x >= box.position.x - 1e-4 and cam.target.x <= box.end.x + 1e-4,
				"pan clamps X inside bounds (x=%.2f)" % cam.target.x)
		check(cam.target.z >= box.position.z - 1e-4 and cam.target.z <= box.end.z + 1e-4,
				"pan clamps Z inside bounds (z=%.2f)" % cam.target.z)

	cam.focus(Vector3(500.0, 50.0, -500.0))
	check(_approx(cam.target.x, box.end.x), "focus clamps X to bounds.end.x")
	check(_approx(cam.target.y, box.end.y), "focus clamps Y to bounds.end.y")
	check(_approx(cam.target.z, box.position.z), "focus clamps Z to bounds.position.z")

	cam.free()


func test_world_view_synthetic() -> void:
	var dir := TestCase.tmp_dir().path_join("world_view_synth")
	ImportJob.remove_dir_recursive(dir)

	var levels_rows := [
		["General", [["NumLevels", "1"]]],
		["Level01", [
			["Name", "Tiny"],
			["UniqueName", "Tiny"],
			["ScenarioName", "data/Scenario/Tiny.ini"],
			["Description", "Synthetic tiny world."],
		]],
	]
	var scenario_rows := [
		["ScenarioName", "Tiny"],
		["LightMultiplier", "1,1,1"],
		["NumTerrainMeshes", "1"],
		["TerrainMesh0", "data/terrain/Tiny/terrain.mesh"],
		["SkyMesh", "data/terrain/sky.mesh"],
		["MinZoomFOV", "0.01"],
		["MaxZoomFOV", "0.1"],
		["fog", [
			["farClipPlane", "1000.0f"],
			["fogStartElevation", "0"],
			["fogEndElevation", "20"],
			["outsideFogColor", "50,50,50"],
		]],
	]
	check(_write_text(dir.path_join("terrain/levels.json"), JSON.stringify(levels_rows)), "write levels.json")
	check(_write_text(dir.path_join("scenario/tiny.json"), JSON.stringify(scenario_rows)), "write tiny.json")
	check_eq(_save_box_glb(dir.path_join("terrain/tiny/terrain.glb"), Vector3(100.0, 4.0, 80.0), Vector3(10.0, 2.0, -5.0)),
			OK, "save tiny terrain.glb")
	check_eq(_save_box_glb(dir.path_join("terrain/sky.glb"), Vector3(400.0, 200.0, 400.0), Vector3.ZERO),
			OK, "save tiny sky.glb")

	var packed: PackedScene = load(_WORLD_VIEW_SCENE_PATH)
	check(packed != null, "world_view.tscn loads")
	if packed != null:
		var view: Control = packed.instantiate()
		view.call("set_import_dir", dir)
		check(bool(view.call("select_level", "Tiny")), "select Tiny level")
		var world: World = view.call("get_world")
		var cam: GameCamera = view.call("get_camera")
		var aabb := world.terrain_aabb()
		check(aabb.size.length() > 0.0, "synthetic terrain_aabb non-empty")
		check(not world.use_scene_light, "use_scene_light defaults to false")
		check_eq(cam.bounds, aabb, "camera bounds set from terrain_aabb")
		check(cam.target.distance_to(aabb.get_center()) < 1e-3, "camera centred on terrain_aabb")
		view.free()

	ImportJob.remove_dir_recursive(dir)


func test_imported_scenarios() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var lvls := Scenario.levels(imp_dir)
	check_eq(lvls.size(), 3, "ST_IMPORT levels() returns 3 levels")

	var world := World.new()
	for lvl in lvls:
		var unique_name := String(lvl["unique_name"])
		var started := Time.get_ticks_usec()
		var ok := world.load_scenario(imp_dir, unique_name)
		var elapsed_ms := float(Time.get_ticks_usec() - started) / 1000.0

		check(ok, "load_scenario(%s) succeeds" % unique_name)
		var aabb := world.terrain_aabb()
		check(aabb.size.length() > 0.0, "%s has non-empty terrain_aabb" % unique_name)
		var settings := world.get_settings()
		var min_fov := float(settings.get("min_fov", 0.0))
		var max_fov := float(settings.get("max_fov", 0.0))
		check(min_fov > 0.0 and min_fov < max_fov,
				"%s FOV bounds valid (min=%.4f, max=%.4f)" % [unique_name, min_fov, max_fov])
		print("World: loaded %s in %.1f ms (aabb size=%s, fov=[%.4f, %.4f])"
				% [unique_name, elapsed_ms, str(aabb.size), min_fov, max_fov])

	world.free()
