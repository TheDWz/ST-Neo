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

	# Spawn view: loading a level zooms to start_fov (clamped) and resets the yaw.
	cam.yaw_deg = 45.0
	cam.configure_scenario({"min_fov": 0.009, "max_fov": 0.09})
	check(_approx(cam.zoom_fov, cam.start_fov), "level load zooms to start_fov")
	check(_approx(cam.yaw_deg, 315.0), "level load resets the yaw")
	cam.configure_scenario({"min_fov": 0.05, "max_fov": 0.2})
	check(_approx(cam.zoom_fov, 0.05), "start_fov is clamped to the map's limits")
	cam.configure_scenario({"unique_name": "City", "min_fov": 0.008, "max_fov": 0.2})
	check(_approx(cam.zoom_fov, 0.059), "City starts at its own measured zoom")
	cam.configure_scenario({"min_fov": 0.009, "max_fov": 0.09})

	# Zoom clamps at both ends without engine errors (even when min_fov * scale < 1 deg).
	for _i in 40:
		cam.zoom_in()
	check(_approx(cam.zoom_fov, 0.009), "zoom_in clamps at min_fov (got %.5f)" % cam.zoom_fov)
	check(cam.fov >= 1.0, "Godot Camera3D.fov stays >= 1.0 (got %.3f)" % cam.fov)
	var min_height := cam.visible_width()

	for _i in 40:
		cam.zoom_out()
	check(_approx(cam.zoom_fov, 0.09), "zoom_out clamps at max_fov (got %.5f)" % cam.zoom_fov)
	var max_height := cam.visible_width()
	check(max_height > min_height * 5.0, "zooming out increases visible height")

	# 4 rotations return to the starting yaw (315 deg).
	check(_approx(cam.yaw_deg, 315.0), "yaw starts at 315 deg")
	for _i in 4:
		cam.rotate_left()
		cam.finish_rotation()
	check(_approx(cam.yaw_deg, 315.0), "4 left rotations return to 315 deg (got %.2f)" % cam.yaw_deg)

	for _i in 4:
		cam.rotate_right()
	cam.finish_rotation()
	check(_approx(cam.yaw_deg, 315.0), "4 right rotations return to 315 deg (got %.2f)" % cam.yaw_deg)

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


func test_game_camera_hor_plus_and_zoom_factors() -> void:
	# AlphaYellow's Widescreen & FOV Fix: 4:3 unchanged, wider screens keep the 4:3 vertical view.
	check(_approx(GameCamera.hor_plus_fov_deg(10.0, 4.0 / 3.0), 10.0), "4:3 keeps the original FOV")
	var wide := GameCamera.hor_plus_fov_deg(10.0, 16.0 / 9.0)
	check(wide > 13.0 and wide < 13.4, "16:9 widens a 10-degree FOV to about 13.3 (got %.3f)" % wide)
	var v43 := tan(deg_to_rad(10.0) * 0.5) / (4.0 / 3.0)
	var v169 := tan(deg_to_rad(wide) * 0.5) / (16.0 / 9.0)
	check(_approx(v43, v169), "the vertical view is the same at 4:3 and 16:9")
	var cam := GameCamera.new()
	cam.fov_factor = 2.0
	cam.zoom_factor = 3.0
	cam.configure_scenario({"min_fov": 0.009, "max_fov": 0.09})
	check(_approx(cam.max_fov, 0.18), "FOVFactor widens the zoom-out limit")
	check(_approx(cam.min_fov, 0.003), "ZoomFactor deepens the zoom-in limit")
	cam.free()


func test_game_camera_depth_slice() -> void:
	var cam := GameCamera.new()
	cam.min_fov = 0.009
	cam.max_fov = 0.09

	# Below 1 deg Godot FOV, the camera pulls its eye closer than cam.distance; the slice
	# brackets the actual eye-to-target distance.
	for _i in 40:
		cam.zoom_in()
	var near_min := cam.near
	var far_min := cam.shadow_max_distance()
	var eye_min := cam.position.distance_to(cam.target)
	check(1.0 < near_min and near_min < eye_min and eye_min < far_min,
			"min zoom depth slice brackets eye distance (near=%.1f, eye=%.1f, far=%.1f)" % [near_min, eye_min, far_min])

	# Above 1 deg FOV the eye stays at cam.distance; zooming out widens the slice on both sides.
	cam.configure_scenario({"min_fov": 0.009, "max_fov": 0.09})
	var near_mid := cam.near
	var far_mid := cam.shadow_max_distance()
	check(1.0 < near_mid and near_mid < cam.distance and cam.distance < far_mid,
			"start zoom depth slice brackets distance (near=%.1f, dist=%.1f, far=%.1f)" % [near_mid, cam.distance, far_mid])

	for _i in 40:
		cam.zoom_out()
	var near_max := cam.near
	var far_max := cam.shadow_max_distance()
	check(1.0 < near_max and near_max < cam.distance and cam.distance < far_max,
			"max zoom depth slice brackets distance (near=%.1f, dist=%.1f, far=%.1f)" % [near_max, cam.distance, far_max])
	check(near_max < near_mid, "zooming out reduces near (%.1f < %.1f)" % [near_max, near_mid])
	check(far_max > far_mid and far_max > far_min,
			"zooming out increases shadow_max_distance (%.1f > %.1f, %.1f)" % [far_max, far_mid, far_min])
	check((far_max - near_max) > (far_min - near_min),
			"zooming out widens depth slice (%.1f > %.1f)" % [far_max - near_max, far_min - near_min])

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
		check(world.shadows, "shadows defaults to true")
		check_eq(cam.bounds, aabb, "camera bounds set from terrain_aabb")
		check(cam.target.distance_to(aabb.get_center()) < 1e-3, "camera centred on terrain_aabb")
		view.free()

	ImportJob.remove_dir_recursive(dir)


static func _write_bytes(path: String, data: PackedByteArray) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(data)
	f.close()
	return true


static func _tiny_wav() -> PackedByteArray:
	var frames := 2205
	var out := PackedByteArray()
	out.resize(44 + frames * 2)
	out.encode_u32(0, 0x46464952)  # RIFF
	out.encode_u32(4, 36 + frames * 2)
	out.encode_u32(8, 0x45564157)  # WAVE
	out.encode_u32(12, 0x20746d66)  # fmt
	out.encode_u32(16, 16)
	out.encode_u16(20, 1)
	out.encode_u16(22, 1)
	out.encode_u32(24, 22050)
	out.encode_u32(28, 44100)
	out.encode_u16(32, 2)
	out.encode_u16(34, 16)
	out.encode_u32(36, 0x61746164)  # data
	out.encode_u32(40, frames * 2)
	return out


func test_world_attachments_synthetic() -> void:
	var dir := TestCase.tmp_dir().path_join("world_attachments_synth")
	ImportJob.remove_dir_recursive(dir)

	var levels_rows := [
		["General", [["NumLevels", "1"]]],
		["Level01", [
			["Name", "Props"],
			["UniqueName", "Props"],
			["ScenarioName", "data/Scenario/Props.ini"],
			["Description", "Synthetic attachments."],
		]],
	]
	var scenario_rows := [
		["ScenarioName", "Props"],
		["LightMultiplier", "1,1,1"],
		["NumTerrainMeshes", "1"],
		["TerrainMesh0", "data/terrain/Props/terrain.mesh"],
		["SkyMesh", "data/terrain/sky.mesh"],
		["MinZoomFOV", "0.01"],
		["MaxZoomFOV", "0.1"],
	]
	var psys_rows := [
		["DefaultParticleSize", "0.5"],
		["DefaultLifespan", "1.0"],
		["Range", "5.0"],
		["VolumeGenerator", [["ParticlesPerSecond", "10"], ["EmitCount", "1"]]],
	]
	# File space Z-up: translation (10, 20, 3) -> Godot (10, 3, -20)
	var nodes_json := [
		{
			"mesh": 0, "id": 1020,
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 10, 20, 3],
			"kind": "xref", "file": "Tree_A.mesh", "name": "tree1",
		},
		{
			"mesh": 0, "id": 1020,
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, -5, 15, 0],
			"kind": "xref", "file": "Tree_A.mesh", "name": "tree2",
		},
		{
			"mesh": 0, "id": 62,
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 4, 8, 2],
			"kind": "particles", "psys": "data/particles/Vent.PSYS",
		},
		{
			"mesh": 0, "id": 62,
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 1, 2, 3],
			"kind": "sound", "mode": "loop", "max_distance": 0.0, "min_distance": 0.0,
			"entries": [{"wav": "data\\sounds\\general\\amb.wav", "weight": 1.0, "delay": 0.0}],
		},
		{
			"mesh": 0, "id": 50003,
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 10, 20, 5],
			"kind": "area", "name": "camerabounds",
			"min": [-30, -40, -2], "max": [30, 40, 2],
		},
	]
	check(_write_text(dir.path_join("terrain/levels.json"), JSON.stringify(levels_rows)), "write levels.json")
	check(_write_text(dir.path_join("scenario/props.json"), JSON.stringify(scenario_rows)), "write props.json")
	check(_write_text(dir.path_join("terrain/props/terrain.nodes.json"), JSON.stringify(nodes_json)), "write nodes.json")
	check(_write_text(dir.path_join("particles/vent.json"), JSON.stringify(psys_rows)), "write vent.json")
	check(_write_bytes(dir.path_join("sounds/general/amb.wav"), _tiny_wav()), "write amb.wav")
	check_eq(_save_box_glb(dir.path_join("terrain/props/terrain.glb"), Vector3(200, 4, 200), Vector3.ZERO), OK, "save terrain")
	check_eq(_save_box_glb(dir.path_join("terrain/props/tree_a.glb"), Vector3(2, 6, 2), Vector3.ZERO), OK, "save tree_a")
	check_eq(_save_box_glb(dir.path_join("terrain/sky.glb"), Vector3(400, 200, 400), Vector3.ZERO), OK, "save sky")

	var packed: PackedScene = load(_WORLD_VIEW_SCENE_PATH)
	check(packed != null, "world_view.tscn loads")
	if packed != null:
		var view: Control = packed.instantiate()
		view.call("set_import_dir", dir)
		check(bool(view.call("select_level", "Props")), "select Props level")
		var world: World = view.call("get_world")
		var cam: GameCamera = view.call("get_camera")
		var att := world.get_node_or_null("Attachments")
		check(att != null, "Attachments node created")
		if att != null:
			check_eq(att.get_child_count(), 4, "2 xrefs + 1 particle + 1 sound")
			var tree1 := att.get_node_or_null("tree1") as Node3D
			check(tree1 != null, "xref tree1 added")
			if tree1 != null:
				check(tree1.position.distance_to(Vector3(10.0, 3.0, -20.0)) < 1e-4,
						"tree1 placed at converted position, got %s" % str(tree1.position))
			var emitters := att.find_children("*", "PsysEmitter", false, false)
			check_eq(emitters.size(), 1, "1 PsysEmitter added")
			var sounds := att.find_children("*", "AmbientSound", false, false)
			check_eq(sounds.size(), 1, "1 AmbientSound added")
			if sounds.size() == 1:
				var amb := sounds[0] as AmbientSound
				var player := amb.get_player()
				check(player != null, "ambient sound player exists")
				if player != null:
					check_eq(player.attenuation_model, AudioStreamPlayer3D.ATTENUATION_DISABLED,
							"radius 0 sound uses ATTENUATION_DISABLED")

		# File space min (-20, -20, 3), max (40, 60, 7) -> Godot min (-20, 3, -60), max (40, 7, 20)
		var cb := world.camera_bounds()
		check(cb.position.distance_to(Vector3(-20.0, 3.0, -60.0)) < 1e-4, "camera_bounds position: %s" % str(cb.position))
		check(cb.size.distance_to(Vector3(60.0, 4.0, 80.0)) < 1e-4, "camera_bounds size: %s" % str(cb.size))
		check_eq(cam.bounds, cb, "WorldView uses camera_bounds()")
		check(cam.target.distance_to(cb.get_center()) < 1e-3, "without a spawn point the camera starts at the camera_bounds() centre")
		view.free()

	ImportJob.remove_dir_recursive(dir)


func test_world_missing_attachments_warn() -> void:
	expected_errors = 2  # 1 warning for missing xref glb, 1 warning for missing psys
	var dir := TestCase.tmp_dir().path_join("world_missing_att")
	ImportJob.remove_dir_recursive(dir)

	var scenario_rows := [
		["ScenarioName", "Missing"],
		["NumTerrainMeshes", "1"],
		["TerrainMesh0", "data/terrain/Missing/terrain.mesh"],
	]
	var nodes_json := [
		{
			"mesh": 0, "id": 1020,
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0],
			"kind": "xref", "file": "DoesNotExist.mesh", "name": "ghost",
		},
		{
			"mesh": 0, "id": 62,
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0],
			"kind": "particles", "psys": "data/particles/NoSuch.PSYS",
		},
	]
	check(_write_text(dir.path_join("scenario/missing.json"), JSON.stringify(scenario_rows)), "write missing.json")
	check(_write_text(dir.path_join("terrain/missing/terrain.nodes.json"), JSON.stringify(nodes_json)), "write nodes.json")
	check_eq(_save_box_glb(dir.path_join("terrain/missing/terrain.glb"), Vector3(20, 2, 20), Vector3.ZERO), OK, "save terrain")

	var world := World.new()
	check(world.load_scenario(dir, "missing"), "load_scenario succeeds despite missing xref and psys")
	world.free()
	ImportJob.remove_dir_recursive(dir)


func test_imported_scenarios() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var lvls := Scenario.levels(imp_dir)
	check_eq(lvls.size(), 3, "ST_IMPORT levels() returns 3 levels")

	var expected_xrefs := {"beach": 144, "city": 18, "farmland": 47}
	var expected_particles := {"beach": 0, "city": 2, "farmland": 0}
	var expected_sounds := {"beach": 1, "city": 1, "farmland": 3}
	var total_sounds := 0

	var world := World.new()
	for lvl in lvls:
		var unique_name := String(lvl["unique_name"])
		var key := unique_name.to_lower()
		var started := Time.get_ticks_usec()
		var ok := world.load_scenario(imp_dir, unique_name)
		var elapsed_ms := float(Time.get_ticks_usec() - started) / 1000.0

		check(ok, "load_scenario(%s) succeeds" % unique_name)
		var aabb := world.terrain_aabb()
		check(aabb.size.length() > 0.0, "%s has non-empty terrain_aabb" % unique_name)
		var cb := world.camera_bounds()
		check(cb != aabb, "%s uses camerabounds area rather than terrain_aabb" % unique_name)
		check(cb.size.x >= 180.0 and cb.size.x <= 320.0,
				"%s camera_bounds width ~200m (got %.1f)" % [unique_name, cb.size.x])
		check(cb.size.z >= 180.0 and cb.size.z <= 320.0,
				"%s camera_bounds depth ~200m (got %.1f)" % [unique_name, cb.size.z])
		check(cb.position.x >= aabb.position.x and cb.end.x <= aabb.end.x
				and cb.position.z >= aabb.position.z and cb.end.z <= aabb.end.z,
				"%s camera_bounds lies inside terrain_aabb horizontally (cb=%s terrain=%s)" % [unique_name, str(cb), str(aabb)])
		var start := world.start_point()
		check(start.distance_to(cb.get_center()) > 1.0, "%s starts at its spawn point, not the bounds centre" % unique_name)
		check(start.x >= cb.position.x - 1.0 and start.x <= cb.end.x + 1.0 and start.z >= cb.position.z - 1.0
				and start.z <= cb.end.z + 1.0, "%s spawn point %s lies inside camera_bounds" % [unique_name, str(start)])

		var sun := world.sun_direction()
		check(absf(sun.length() - 1.0) <= 1e-3, "%s sun_direction is normalized (len=%.4f)" % [unique_name, sun.length()])
		check(sun.y < -0.5, "%s sunlight points downward (y=%.3f)" % [unique_name, sun.y])
		if key == "farmland":
			var expected_sun := Vector3(-0.529, -0.707, -0.469).normalized()
			check(sun.distance_to(expected_sun) <= 0.02,
					"%s sun_direction matches the file (%s vs %s)" % [unique_name, str(sun), str(expected_sun)])
		var slevel := world.shadow_level()
		check(slevel > 0.0 and slevel < 1.0,
				"%s shadow_level in (0, 1) (got %.4f)" % [unique_name, slevel])
		if key == "farmland":
			check(absf(slevel - 0.2455) < 0.01,
					"%s shadow_level matches node 107 (got %.4f)" % [unique_name, slevel])

		var terrain := world.get_node_or_null("Terrain")
		var has_shadow_pass := false
		if terrain != null:
			for mi in terrain.find_children("*", "MeshInstance3D", true, false):
				var mesh_inst := mi as MeshInstance3D
				if mesh_inst.mesh == null:
					continue
				for s in mesh_inst.mesh.get_surface_count():
					var mat := mesh_inst.get_active_material(s)
					if mat != null and mat.next_pass is ShaderMaterial:
						var sm := mat.next_pass as ShaderMaterial
						if sm.shader != null and sm.shader.resource_path == "res://world/shadow_pass.gdshader":
							has_shadow_pass = true
							break
				if has_shadow_pass:
					break
		check(has_shadow_pass, "%s terrain has shadow_pass next_pass" % unique_name)

		var att := world.get_node_or_null("Attachments")
		check(att != null, "%s has Attachments node" % unique_name)
		if att != null:
			var emitters := att.find_children("*", "PsysEmitter", false, false)
			var sounds := att.find_children("*", "AmbientSound", false, false)
			var xrefs := att.get_child_count() - emitters.size() - sounds.size()
			total_sounds += sounds.size()
			if expected_xrefs.has(key):
				check_eq(xrefs, int(expected_xrefs[key]), "%s xref count" % unique_name)
				check_eq(emitters.size(), int(expected_particles[key]), "%s particle emitter count" % unique_name)
				check_eq(sounds.size(), int(expected_sounds[key]), "%s sound count" % unique_name)

		var settings := world.get_settings()
		var min_fov := float(settings.get("min_fov", 0.0))
		var max_fov := float(settings.get("max_fov", 0.0))
		check(min_fov > 0.0 and min_fov < max_fov,
				"%s FOV bounds valid (min=%.4f, max=%.4f)" % [unique_name, min_fov, max_fov])
		print("World: loaded %s in %.1f ms (cb size=%s, fov=[%.4f, %.4f])"
				% [unique_name, elapsed_ms, str(cb.size), min_fov, max_fov])

	check_eq(total_sounds, 5, "total sound nodes across the three maps")
	world.free()
