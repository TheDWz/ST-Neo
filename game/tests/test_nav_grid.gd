extends TestCase
## Navigation over the lot: routes around blocks, path preference, doors, and the real Farmland map.

const _LEVEL := "Tiny"
const _TERRAIN_SIZE := Vector3(100.0, 4.0, 100.0)


static func _centre(grid: LotGrid, cell: Vector2i) -> Vector2:
	return grid.corner_of(cell) + Vector2(0.5, 0.5)


static func _write_text(path: String, text: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true


static func _save_box_glb(path: String, size: Vector3) -> Error:
	var err := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if err != OK:
		return err
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	root.add_child(mi)
	var saved := MeshBuilder.save_glb(root, path)
	root.free()
	return saved


static func _block_def() -> BuildingDef:
	return BuildingDef.from_pairs("TestBlock", "food", false, [
		["MeshExterior", "Data\\Buildings\\Test\\TestBlock.mesh"],
		["UniqueName", "TestBlock"],
		["Cost", "100"],
	])


static func _plain_def() -> BuildingDef:
	return BuildingDef.from_pairs("PlainBlock", "food", false, [
		["MeshExterior", "Data\\Buildings\\Test\\PlainBlock.mesh"],
		["UniqueName", "PlainBlock"],
		["Cost", "100"],
	])


static func _body_def() -> BuildingDef:
	return BuildingDef.from_pairs("BodyBlock", "food", false, [
		["MeshExterior", "Data\\Buildings\\Test\\BodyBlock.mesh"],
		["UniqueName", "BodyBlock"],
		["Cost", "100"],
	])


## A 100 m lot at the world origin with a 4x4 m unwalkable patch (cells 48..51 x 55..58), plus a
## 4x4 m test building whose sidecar carries a footprint and an interior gridentrance.
func _make_fixture() -> Dictionary:
	var dir := TestCase.tmp_dir().path_join("nav_grid_synth")
	ImportJob.remove_dir_recursive(dir)

	var levels_rows := [
		["General", [["NumLevels", "1"]]],
		["Level01", [
			["Name", "Tiny"],
			["UniqueName", _LEVEL],
			["ScenarioName", "data/Scenario/Tiny.ini"],
			["Description", "Synthetic lot for the navigation grid."],
		]],
	]
	var scenario_rows := [
		["ScenarioName", "Tiny"],
		["LightMultiplier", "1,1,1"],
		["NumTerrainMeshes", "1"],
		["TerrainMesh0", "data/terrain/Tiny/terrain.mesh"],
	]
	var terrain_nodes := [
		{
			"kind": "area", "name": "unwalkable",
			"min": [-2, -9, 0], "max": [2, -5, 1],
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0],
		},
	]
	var block_nodes := [
		{
			"kind": "area", "name": "footprint",
			"min": [-2, -2, 0], "max": [2, 2, 1],
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0],
		},
		{
			"kind": "point", "text": "gridentrance\n",
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -1.5, 0],
		},
	]
	# The same 4x4 footprint without a gridentrance point, for the front-edge fallback.
	var plain_nodes := [
		{
			"kind": "area", "name": "footprint",
			"min": [-2, -2, 0], "max": [2, 2, 1],
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0],
		},
	]

	# An 8x8 footprint around a 4x4 body (two rings of apron), its door in the inner ring.
	var body_nodes := [
		{
			"kind": "area", "name": "footprint",
			"min": [-4, -4, 0], "max": [4, 4, 1],
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0],
		},
		{
			"kind": "area", "name": "unwalkable",
			"min": [-2, -2, 0], "max": [2, 2, 1],
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0],
		},
		{
			"kind": "point", "text": "gridentrance\n",
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -2.5, 0],
		},
	]

	var ok := _write_text(dir.path_join("terrain/levels.json"), JSON.stringify(levels_rows))
	ok = _write_text(dir.path_join("scenario/tiny.json"), JSON.stringify(scenario_rows)) and ok
	ok = _write_text(dir.path_join("terrain/tiny/terrain.nodes.json"), JSON.stringify(terrain_nodes)) and ok
	ok = _write_text(dir.path_join("buildings/test/testblock.nodes.json"), JSON.stringify(block_nodes)) and ok
	ok = _write_text(dir.path_join("buildings/test/plainblock.nodes.json"), JSON.stringify(plain_nodes)) and ok
	ok = _write_text(dir.path_join("buildings/test/bodyblock.nodes.json"), JSON.stringify(body_nodes)) and ok
	ok = _save_box_glb(dir.path_join("buildings/test/bodyblock.glb"), Vector3(8.0, 2.0, 8.0)) == OK and ok
	ok = _save_box_glb(dir.path_join("terrain/tiny/terrain.glb"), _TERRAIN_SIZE) == OK and ok
	ok = _save_box_glb(dir.path_join("buildings/test/testblock.glb"), Vector3(4.0, 2.0, 4.0)) == OK and ok
	ok = _save_box_glb(dir.path_join("buildings/test/plainblock.glb"), Vector3(4.0, 2.0, 4.0)) == OK and ok
	if not ok:
		ImportJob.remove_dir_recursive(dir)
		return {}

	var world := World.new()
	if not world.load_scenario(dir, _LEVEL):
		world.free()
		ImportJob.remove_dir_recursive(dir)
		return {}
	var session := BuildSession.new()
	# The catalog is not used by place(); an empty one keeps the fixture free of catalog files.
	session.setup(dir, world, BuildingCatalog.new())
	return {"world": world, "session": session, "dir": dir}


func _drop(fixture: Dictionary) -> void:
	(fixture["session"] as BuildSession).free()
	(fixture["world"] as World).free()
	ImportJob.remove_dir_recursive(String(fixture["dir"]))


func test_route_goes_around_a_blocked_block() -> void:
	var fixture := _make_fixture()
	check(not fixture.is_empty(), "synthetic lot and session")
	if fixture.is_empty():
		return
	var session: BuildSession = fixture["session"]
	var nav := NavGrid.new()
	nav.setup(session)

	var from_cell := Vector2i(48, 53)
	var to_cell := Vector2i(48, 60)
	check_eq(session.grid.state(from_cell), LotGrid.FREE, "the start is open ground")
	check_eq(session.grid.state(Vector2i(49, 56)), LotGrid.BLOCKED, "the map blocks a 4x4 patch")

	var points := nav.route(from_cell, to_cell)
	check(not points.is_empty(), "a route around the block exists")
	if not points.is_empty():
		check_eq(points[0], _centre(session.grid, from_cell), "route starts at the start cell's centre")
		check_eq(points[points.size() - 1], _centre(session.grid, to_cell), "route ends at the goal's centre")
		var blocked_hits := 0
		var detoured := false
		for p: Vector2 in points:
			var c := session.grid.cell_at(p)
			if c.x >= 48 and c.x <= 51 and c.y >= 55 and c.y <= 58:
				blocked_hits += 1
			if c.x < 48 or c.x > 51:
				detoured = true
		check_eq(blocked_hits, 0, "no route point enters the blocked patch")
		check(detoured, "the route steps around the patch's side")

	check(nav.route(from_cell, Vector2i(49, 56)).is_empty(), "a blocked goal has no route")
	check(nav.route(Vector2i(-1, -1), to_cell).is_empty(), "an off-lot start has no route")

	var nearest := nav.nearest_walkable(Vector2i(49, 56))
	check_eq(session.grid.state(nearest), LotGrid.FREE, "nearest_walkable leaves the blocked patch")
	check(Vector2(nearest).distance_to(Vector2(49, 56)) <= 3.0,
			"nearest_walkable stays close (%s)" % str(nearest))
	# The ring search gives what a scan of the whole lot gives, ties included, from inside blocks and off the lot.
	for target: Vector2i in [Vector2i(49, 56), Vector2i(50, 57), Vector2i(-3, 5), Vector2i(session.grid.size.x + 4, 7)]:
		var want := Vector2i(-1, -1)
		var want_d := INF
		for y in session.grid.size.y:
			for x in session.grid.size.x:
				var d := Vector2(x, y).distance_squared_to(Vector2(target))
				if session.walkable(Vector2i(x, y)) and d < want_d:
					want_d = d
					want = Vector2i(x, y)
		check_eq(nav.nearest_walkable(target), want, "nearest_walkable(%s) matches a full scan" % str(target))
	_drop(fixture)


func test_route_prefers_a_painted_path() -> void:
	var fixture := _make_fixture()
	check(not fixture.is_empty(), "synthetic lot and session")
	if fixture.is_empty():
		return
	var session: BuildSession = fixture["session"]
	var nav := NavGrid.new()
	nav.setup(session)

	var from_cell := Vector2i(10, 20)
	var to_cell := Vector2i(30, 20)
	var line: Array[Vector2i] = []
	for x in range(10, 31):
		var c := Vector2i(x, 21)
		line.append(c)
		check(session.paint(c, GroundTiles.PATH), "paint a path tile at %s" % str(c))
		nav.refresh_cell(c)

	var points := nav.route(from_cell, to_cell)
	check(not points.is_empty(), "a route next to the painted line exists")
	var on_path := 0
	for p: Vector2 in points:
		if session.grid.cell_at(p).y == 21:
			on_path += 1
	check(on_path >= 15, "the route follows the painted line (%d of %d points)" % [on_path, points.size()])

	for c in line:
		check(session.unpaint(c), "unpaint %s" % str(c))
	nav.refresh()
	points = nav.route(from_cell, to_cell)
	check_eq(points.size(), 21, "the straight line is direct again after unpainting")
	on_path = 0
	for p: Vector2 in points:
		if session.grid.cell_at(p).y == 21:
			on_path += 1
	check_eq(on_path, 0, "the route no longer detours to the old line")
	_drop(fixture)


func test_removing_a_building_opens_the_direct_route() -> void:
	var fixture := _make_fixture()
	check(not fixture.is_empty(), "synthetic lot and session")
	if fixture.is_empty():
		return
	var session: BuildSession = fixture["session"]
	var nav := NavGrid.new()
	nav.setup(session)

	var def := _block_def()
	var cell := Vector2i(20, 60)
	var id := session.place(def, cell, 0)
	check(id > 0, "place the 4x4 block")
	var cells: Array[Vector2i] = session.plan(def, cell, 0)["cells"]
	check_eq(cells.size(), 16, "the block covers 4x4 cells")

	var entrance := nav.entrance_cell(id)
	check_eq(entrance, Vector2i(22, 63), "gridentrance lands on the footprint's near edge cell")
	check_eq(session.grid.state(entrance), id, "the door cell is held by the building")
	var door_route := nav.route(Vector2i(20, 57), entrance)
	check(not door_route.is_empty(), "the door is reachable while the building stands")
	if not door_route.is_empty():
		check_eq(door_route[door_route.size() - 1], _centre(session.grid, entrance),
				"the route ends at the door")

	var before := nav.route(Vector2i(20, 57), Vector2i(20, 66))
	check(not before.is_empty(), "a route around the building exists")
	var before_hits := 0
	for p: Vector2 in before:
		if cells.has(session.grid.cell_at(p)):
			before_hits += 1
	check_eq(before_hits, 0, "the route stays out of the building")

	check(session.remove(id) >= 0, "sell the block")
	var after := nav.route(Vector2i(20, 57), Vector2i(20, 66))
	check(not after.is_empty(), "a route still exists")
	check(after.size() <= before.size(), "the direct route is no longer than the detour (%d <= %d)"
			% [after.size(), before.size()])
	var through := 0
	for p: Vector2 in after:
		if cells.has(session.grid.cell_at(p)):
			through += 1
	check(through > 0, "the route crosses the freed cells")
	for c in cells:
		check_eq(session.grid.state(c), LotGrid.FREE, "cell %s is free again" % str(c))
	_drop(fixture)


func test_people_walk_the_apron_to_a_door_but_never_the_body() -> void:
	var fixture := _make_fixture()
	check(not fixture.is_empty(), "synthetic lot and session")
	if fixture.is_empty():
		return
	var session: BuildSession = fixture["session"]
	var nav := NavGrid.new()
	nav.setup(session)

	var def := _body_def()
	var id := session.place(def, Vector2i(20, 60), 0)
	check(id > 0, "place the 8x8 building with a 4x4 body")
	var door := nav.entrance_cell(id)
	check_eq(door, Vector2i(24, 66), "the door is in the inner apron ring")
	var body: Array[Vector2i] = []
	for y in range(62, 66):
		for x in range(22, 26):
			body.append(Vector2i(x, y))
	for c in body:
		check(not session.walkable(c), "body cell %s is solid" % str(c))
	check(session.walkable(Vector2i(20, 60)) and session.walkable(Vector2i(21, 63)), "the apron is walkable")
	check(not nav.route(Vector2i(24, 70), door).is_empty(), "the door behind the outer apron ring is reachable")
	# From the far side of the body, to the door and back: the route goes round the body.
	var round_trip := nav.route(Vector2i(24, 58), door)
	check(not round_trip.is_empty(), "a route from behind the building reaches its door")
	var hits := 0
	for p: Vector2 in round_trip:
		if body.has(session.grid.cell_at(p)):
			hits += 1
	check_eq(hits, 0, "the route never enters the body")

	check(session.remove(id) >= 0, "sell it")
	check(session.walkable(Vector2i(24, 63)), "the body's cells are open ground again")
	_drop(fixture)


func test_entrance_falls_back_to_the_footprint_front() -> void:
	var fixture := _make_fixture()
	check(not fixture.is_empty(), "synthetic lot and session")
	if fixture.is_empty():
		return
	var session: BuildSession = fixture["session"]
	var nav := NavGrid.new()
	nav.setup(session)

	var def := _plain_def()
	var id := session.place(def, Vector2i(40, 40), 0)
	check(id > 0, "place the block with no gridentrance")
	var entrance := nav.entrance_cell(id)
	check_eq(entrance, Vector2i(42, 39), "falls back to 0.5 m outside the middle of the -Z edge")
	check_eq(session.grid.state(entrance), LotGrid.FREE, "the fallback door is open ground")
	check(not nav.route(Vector2i(42, 36), entrance).is_empty(), "a route reaches the fallback door")

	var turned := session.place(def, Vector2i(60, 40), 1)
	check(turned > 0, "place it turned a quarter turn")
	check_eq(nav.entrance_cell(turned), Vector2i(64, 42), "the turned -Z edge faces +X")
	_drop(fixture)


func test_farmland_entrance_route() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	if world.get_settings().is_empty():
		world.free()
		return
	var session := BuildSession.new()
	session.setup(import_dir, world)
	var nav := NavGrid.new()
	var started := Time.get_ticks_usec()
	nav.setup(session)
	var elapsed_ms := float(Time.get_ticks_usec() - started) / 1000.0
	print("NavGrid: setup on Farmland took %.1f ms (grid %s)" % [elapsed_ms, str(session.grid.size)])

	var def := session.catalog.by_unique_name("MathSmall")
	check(def != null, "MathSmall is in the catalog")
	if def == null:
		session.free()
		world.free()
		return
	var cell := session.grid.size / 2
	var id := session.place(def, cell, 0)
	check(id > 0, "place MathSmall mid-lot")
	var entrance := nav.entrance_cell(id)
	check(session.grid.in_bounds(entrance), "the entrance cell is on the lot (%s)" % str(entrance))
	check_eq(session.grid.state(entrance), id, "the entrance cell lies in the building")

	var front := nav.nearest_walkable(Vector2i(session.grid.size.x / 2, session.grid.size.y - 2))
	check_eq(session.grid.state(front), LotGrid.FREE, "the middle-front start is walkable")
	var points := nav.route(front, entrance)
	check(not points.is_empty(), "a route from the middle-front to the entrance exists")
	var building_cells: Array[Vector2i] = session.plan(def, cell, 0)["cells"]
	building_cells.erase(entrance)
	var apron := session.apron_cells(def, cell, 0)
	var hits := 0
	for p: Vector2 in points:
		var c := session.grid.cell_at(p)
		if building_cells.has(c) and not apron.has(c):
			hits += 1
	check_eq(hits, 0, "the route crosses the building only on its walkway, to the door")

	check(session.remove(id) >= 0, "sell MathSmall")
	for c in building_cells:
		check_eq(session.grid.state(c), LotGrid.FREE, "cell %s is free after the sale" % str(c))
	check(not nav.route(front, entrance).is_empty(), "a route to the old entrance cell exists again")
	session.free()
	world.free()
