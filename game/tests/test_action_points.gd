extends TestCase
## Unit tests for ActionPointDef, plus ST_IMPORT data validation.

## Identity 3x3 with translation (1, 2, 3), in the mesh's own (Z-up) axes.
const _WORLD := [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 1.0, 2.0, 3.0]


static func _write_json(path: String, data: Variant) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	return true


static func _find(dir_path: String, suffix: String, out: PackedStringArray) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for file in dir.get_files():
		if file.to_lower().ends_with(suffix):
			out.append(dir_path.path_join(file))
	for sub in dir.get_directories():
		_find(dir_path.path_join(sub), suffix, out)


func test_fixture_load_and_nodes() -> void:
	var dir := TestCase.tmp_dir().path_join("action_points_fixture")
	ImportJob.remove_dir_recursive(dir)

	var bench := [
		["PointInfo", [
			["0", ""],
			["1", ""],
			["ActionPointType", "0"],
			["DecayRate", ".001"],
		]],
		["Animation1", [
			["Weight", "2"],
			["Animation", "Sit_Learn"],
		]],
		["Animation2", [
			["Weight", "1"],
			["Animation", "Sit_Learn2"],
			["BeginAnimation", "NILL"],
		]],
		["GoofAnimation1", [
			["Weight", "1"],
			["Animation", "Sit_Goof"],
		]],
	]
	var goof := [
		["PointInfo", [
			["ActionPointType", "6"],
			["DecayRate", "0"],
		]],
		["Animation0", [
			["Weight", "1"],
			["Animation", "Idle"],
		]],
	]
	check(_write_json(dir.path_join("buildings/actionpoints/artlarge/learnbench.json"), bench), "write LearnBench")
	check(_write_json(dir.path_join("buildings/actionpoints/genericoneshotgoof.json"), goof), "write OneShotGoof")

	var defs := ActionPointDef.load_all(dir)
	check_eq(defs.size(), 2, "load_all loads two files")
	var bench_def: ActionPointDef = defs.get("data/buildings/actionpoints/artlarge/learnbench.ini")
	check(bench_def != null, "load_all keys use the lower-case game ini path")
	if bench_def != null:
		check_eq(bench_def.kind, ActionPointDef.Kind.LEARN, "LearnBench kind")
		check_eq(bench_def.decay_rate, 0.001, "LearnBench decay_rate")
		check_eq(bench_def.animations.size(), 2, "only AnimationN sections are animations")
		check_eq(bench_def.animations[0]["name"], "Sit_Learn", "first animation name")
		check_eq(bench_def.animations[0]["weight"], 2, "first animation weight")
		check_eq(bench_def.animations[1]["name"], "Sit_Learn2", "second animation name")
		check_eq(bench_def.raw.get("1", "missing"), "", "raw keeps the comment-line junk keys")
	var goof_def: ActionPointDef = defs.get("data/buildings/actionpoints/genericoneshotgoof.ini")
	check(goof_def != null, "OneShotGoof loaded")
	if goof_def != null:
		check_eq(goof_def.kind, ActionPointDef.Kind.ONE_SHOT_GOOF, "OneShotGoof kind")
		check_eq(goof_def.animations[0]["weight"], 1, "Animation0 is accepted")

	var nodes := [
		{"kind": "point",
				"text": "actionpoint\ninifile=data/buildings/actionpoints/ArtLarge/LearnBench.ini\r\nuseposition=seat3_sit",
				"world": _WORLD},
		{"kind": "point",
				"text": "actionpoint,id=1\nuseposition=seat02\r\ninifile = data\\buildings\\actionpoints\\GenericOneShotGoof.ini",
				"world": _WORLD},
		{"kind": "point", "text": "seat3_sit", "world": _WORLD},
		{"kind": "point", "text": "gridentrance", "world": [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 5.0, 0.0, 0.0]},
		{"kind": "area", "name": "footprint", "world": _WORLD},
	]
	var nodes_path := dir.path_join("nodes/test.nodes.json")
	check(_write_json(nodes_path, nodes), "write test.nodes.json")

	var points := ActionPointDef.points_in(nodes_path)
	check_eq(points.size(), 2, "points_in skips named seats, areas and entrances")
	if points.size() == 2:
		check_eq(points[0]["def_path"], "data/buildings/actionpoints/artlarge/learnbench.ini", "def_path is lower-case")
		check_eq(points[0]["use_position"], "seat3_sit", "use_position")
		var first: Transform3D = points[0]["transform"]
		check_eq(first.origin, Vector3(1.0, 3.0, -2.0), "transform maps file axes to Godot axes")
		check_eq(points[1]["def_path"], "data/buildings/actionpoints/genericoneshotgoof.ini",
				"backslashes and spaces normalize")
		check_eq(points[1]["use_position"], "seat02", "use_position is kept as written")

	var entrance: Variant = ActionPointDef.entrance_of(nodes_path)
	check(entrance is Transform3D, "entrance_of finds gridentrance")
	if entrance is Transform3D:
		var xf: Transform3D = entrance
		check_eq(xf.origin, Vector3(5.0, 0.0, 0.0), "entrance transform")

	var plain_nodes_path := dir.path_join("nodes/plain.nodes.json")
	check(_write_json(plain_nodes_path, [{"kind": "point", "text": "seat1_sit", "world": _WORLD}]), "write plain nodes")
	check(ActionPointDef.entrance_of(plain_nodes_path) == null, "entrance_of is null without gridentrance")

	ImportJob.remove_dir_recursive(dir)


func test_imported_action_points() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var defs := ActionPointDef.load_all(imp_dir)
	var ap_files := PackedStringArray()
	_find(imp_dir.path_join("buildings/actionpoints"), ".json", ap_files)
	check_eq(defs.size(), ap_files.size(), "every action point JSON file loads")
	check(defs.size() > 0, "ST_IMPORT has action point definitions")

	var bench: ActionPointDef = defs.get("data/buildings/actionpoints/artlarge/learnbench.ini")
	check(bench != null, "ArtLarge LearnBench loaded")
	if bench != null:
		check_eq(bench.kind, ActionPointDef.Kind.LEARN, "ArtLarge LearnBench kind")
		check_eq(bench.decay_rate, 0.001, "ArtLarge LearnBench decay_rate")
		check_eq(bench.animations.size(), 3, "ArtLarge LearnBench has three animations")
		check_eq(bench.animations[0]["name"], "Sit_Learn", "ArtLarge LearnBench first animation")
		check_eq(bench.animations[0]["weight"], 2, "ArtLarge LearnBench first weight")

	var nodes_paths := PackedStringArray()
	_find(imp_dir.path_join("buildings"), ".nodes.json", nodes_paths)
	var point_count := 0
	var misses := PackedStringArray()
	for nodes_path: String in nodes_paths:
		for point: Dictionary in ActionPointDef.points_in(nodes_path):
			point_count += 1
			var def_path := String(point["def_path"])
			if not defs.has(def_path):
				misses.append(def_path)
	print("ActionPointDef: %d action points in %d node files resolve to %d defs (%d misses)"
			% [point_count, nodes_paths.size(), defs.size(), misses.size()])
	check(point_count > 0, "building nodes reference action points")
	check_eq(misses.size(), 0, "every referenced action point resolves (first misses: %s)" % str(misses.slice(0, 5)))

	var catalog := BuildingCatalog.load_from(imp_dir)
	var art := catalog.get_def("Art_Large")
	check(art != null, "Art_Large exists")
	if art != null:
		var interior_nodes := BuildingCatalog.glb_path(imp_dir, art.mesh_interior).get_basename() + ".nodes.json"
		var learn_points := 0
		for point: Dictionary in ActionPointDef.points_in(interior_nodes):
			var def_path := String(point["def_path"])
			if defs.has(def_path) and (defs[def_path] as ActionPointDef).kind == ActionPointDef.Kind.LEARN:
				learn_points += 1
		check(learn_points > 0, "ArtLarge's interior has LEARN points (%d)" % learn_points)
