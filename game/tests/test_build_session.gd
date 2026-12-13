extends TestCase
## Money, calendar and building, checked against numbers recorded from the original (Farmland,
## Instant Action, 0 students): docs/plans/m4-building.md, "Oracle findings".


func test_sale_value_matches_the_original() -> void:
	# An $800 soda machine (DecayRate 0.0005) read $390 at 1-45 s, $380 at 60-90 s, $370 at 120 s.
	for t in [1.0, 10.0, 45.0]:
		check_eq(Ledger.sale_value(800, 0.0005, t), 390, "value at %d s" % t)
	for t in [60.0, 90.0]:
		check_eq(Ledger.sale_value(800, 0.0005, t), 380, "value at %d s" % t)
	check_eq(Ledger.sale_value(800, 0.0005, 120.0), 370, "value at 120 s")
	check_eq(Ledger.sale_value(800, 0.0005, 1e9), 130, "worn out: 33% of the full $400")


func test_ledger() -> void:
	var l := Ledger.new()
	check_eq(l.money, 8000, "Instant Action starts at $8,000")
	check(not l.spend(9000, "build"), "can't buy what you can't afford")
	check_eq(l.money, 8000, "refused purchase changes nothing")
	check(l.spend(800, "build"), "spend")
	l.charge(8000, "operating")
	check_eq(l.money, -800, "running costs can go negative")
	l.earn(300, "sell")
	check_eq(l.entries.size(), 3, "every change is logged")


func test_clock() -> void:
	var c := SchoolClock.new()
	var days: Array[int] = []
	c.day_ended.connect(func(d: int) -> void: days.append(d))
	c.advance(500.0)
	check_eq(c.day, 0, "Day 0 holds until the first build")
	c.start()
	c.advance(c.day0_length)
	check_eq(days, [1], "the bus ends Day 0")
	c.advance(69.0)
	check_eq(c.phase(), "class", "class first")
	c.advance(2.0)
	check_eq(c.phase(), "break", "then break")
	c.speed = 4
	c.advance(25.0)  # 100 game seconds
	check_eq(days, [1, 2], "one more day ended")
	c.speed = 0
	c.advance(1000.0)
	check_eq(c.day, 2, "paused")


func test_day_zero_lasts_the_bus_trip() -> void:
	# docs/challenges.md "Day 0": 11 s on Farmland, 21 on Beach and City, then 100-second days.
	for level: String in ["Farmland", "Beach", "City"]:
		var trip: float = SchoolClock.BUS_SECONDS[level.to_lower()]
		var c := SchoolClock.new()
		c.set_level(level)
		var days: Array[int] = []
		c.day_ended.connect(func(d: int) -> void: days.append(d))
		c.advance(500.0)
		check_eq(c.day, 0, "%s: no bus before the first building" % level)
		c.start()
		c.advance(trip - 0.5)
		check_eq(c.day, 0, "%s: still Day 0 just before the bus" % level)
		c.advance(0.5)
		check_eq([c.day, days], [1, [1]], "%s: Day 1 when the bus arrives, %d s after the first building" % [level, trip])
		c.advance(99.5)
		check_eq(c.day, 1, "%s: Day 1 is a full 100 s" % level)
		c.advance(0.5)
		check_eq(days, [1, 2], "%s: then Day 2" % level)


func test_only_a_building_sends_the_bus() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var s := BuildSession.new()
	s.setup(import_dir, world)
	s.clock.set_level("Farmland")
	var sim := SchoolSim.new()
	sim.setup(s, PeopleCatalog.load_from(import_dir), 1)
	sim.health.disable()
	var cell := s.grid.size / 2
	check(s.paint(cell, GroundTiles.PATH, 3), "paint a path")
	check(s.place(s.catalog.get_def("Tree1"), cell + Vector2i(0, 8), 0) > 0, "place a decoration")
	var teacher := Person.new()
	teacher.type = sim.people.staff_of_type("Teacher")[0]
	teacher.salary = 500
	sim.hire(teacher)
	check(not s.clock.started, "a decoration, a path and a hire don't send the bus")
	s.ledger.money = 8000  # whatever the path and the tree cost
	check(s.place(s.catalog.get_def("SodaMachineA"), cell + Vector2i(10, 0), 0) > 0, "place a building")
	check_eq(s.ledger.money, 7200, "$800")
	for t in 10:
		s.clock.advance(1.0)
	check_eq(s.ledger.money, 7200, "no day end for 10 s")
	s.clock.advance(1.0)
	# An ordinary day end: running costs and salaries, and no income with no students.
	check_eq([s.clock.day, s.ledger.money], [1, 7200 - 10 - 500], "Day 1 after 11 s: costs charged, nothing earned")
	check(not s.ledger.entries.any(func(e: Dictionary) -> bool: return e["kind"] == "income"), "no income entry")
	s.free()
	world.free()


func test_oracle_sequence() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var s := BuildSession.new()
	s.setup(import_dir, world)
	var soda := s.catalog.get_def("SodaMachineA")
	var cell := s.grid.size / 2
	var id := s.place(soda, cell, 0)
	check(id > 0, "place a soda machine mid-lot")
	check_eq(s.ledger.money, 7200, "$8,000 - $800")
	check(s.check(soda, cell, 0) == "blocked", "the same cells are now taken")
	s.clock.advance(60.0)
	check_eq(s.remove(id), 380, "sold after ~a minute for $380")
	check_eq(s.ledger.money, 7570, "the $10 for Day 0's end (after 21 s) came first")
	check(s.place(soda, cell, 1) > 0, "the cells are free again")
	check_eq(s.ledger.money, 6770, "second soda machine")
	s.clock.advance(400.0 - 60.0)  # day ends at 121, 221 and 321 s
	check_eq(s.ledger.money, 6740, "three more days of operating cost")
	check(s.check(s.catalog.get_def("Art_Large"), Vector2i(10, 120), 0) == "locked", "Art_Large needs buildings first")
	s.free()
	world.free()


func test_wear_stops_at_worn_out() -> void:
	# The original's Portable Math ($1,500): $740 on Day 1, $30-40 less a day, then $240 from Day 14 on.
	check_eq(Ledger.sale_value(1500, 0.0005, 20.0), 740, "a fresh classroom")
	check_eq(Ledger.sale_value(1500, 0.0005, 1320.0), 250, "Day 13")
	check_eq(Ledger.sale_value(1500, 0.0005, 4500.0), 240, "worn out: the value stops falling")


func test_unlocks_follow_what_is_standing() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var s := BuildSession.new()
	s.setup(import_dir, world)
	s.ledger.earn(500000, "test")
	var cafe := s.catalog.by_unique_name("Classic")
	check_eq(_names(s.missing_prerequisites(cafe)),
			PackedStringArray(["CandyMachineA", "CandyMachineB", "SodaMachineA", "SodaMachineB", "DetentionCenterSmall"]),
			"the Classic Cafe starts needing all five")
	check_eq(s.check(cafe, s.grid.size / 2, 0), "locked", "a locked building can't be placed")
	check(s.place(cafe, s.grid.size / 2, 0) == 0, "place() refuses it")
	var potty := _place(s, "Port_o_potty")
	var candy := _place(s, "CandyMachineA")
	check_eq(_names(s.missing_prerequisites(cafe)),
			PackedStringArray(["SodaMachineA", "SodaMachineB", "DetentionCenterSmall"]),
			"Candy Machine A counts as B too, so only the soda machines and a detention center are left")
	var soda := _place(s, "SodaMachineB")
	check_eq(_names(s.missing_prerequisites(cafe)), PackedStringArray(["DetentionCenterSmall"]),
			"Soda Machine B counts as A too")
	var detention := _place(s, "DetentionCenterMedium")
	check(detention == 0, "Medium Detention needs a Small one first")
	detention = _place(s, "DetentionCenterSmall")
	check(detention > 0 and s.missing_prerequisites(cafe).is_empty(), "the cafe unlocks")
	var cafe_id := _place(s, "Classic")
	check(cafe_id > 0, "and can be placed")
	# A Medium counts as a Small (not the other way round), and selling re-locks silently.
	var small := s.catalog.by_unique_name("DetentionCenterSmall")
	var medium := s.catalog.by_unique_name("DetentionCenterMedium")
	check_eq(s.built_count(small), 1, "one Small standing")
	check_eq(s.built_count(medium), 0, "a Small doesn't count as a Medium")
	s.remove(cafe_id)
	s.remove(soda)
	check_eq(_names(s.missing_prerequisites(cafe)), PackedStringArray(["SodaMachineA", "SodaMachineB"]),
			"selling the soda machine locks the cafe again")
	check_eq(s.check(cafe, s.grid.size / 2, 0), "locked", "and it can't be placed again")
	check(potty > 0 and candy > 0, "the others stand")
	s.free()
	world.free()


func test_a_standing_building_is_unlocked_whatever_it_needs() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var s := BuildSession.new()
	s.setup(import_dir, world)
	var art := s.catalog.get_def("Art_Large")
	check(not s.missing_prerequisites(art).is_empty(), "Art_Large is locked")
	# A preset school can stand one without its prerequisites: build it by bypassing check().
	s._placed[999] = {"def": art, "node": null, "built_at": 0.0, "rot": 0}
	check(s.missing_prerequisites(art).is_empty(), "a standing Art_Large unlocks its own type")
	s._placed.erase(999)
	s.free()
	world.free()


func _names(defs: Array[BuildingDef]) -> PackedStringArray:
	var names := PackedStringArray()
	for d in defs:
		names.append(d.unique_name)
	return names


# Places the building with this UniqueName on the first free spot near the lot's middle.
func _place(s: BuildSession, unique_name: String) -> int:
	var def := s.catalog.by_unique_name(unique_name)
	for r in range(0, 40, 2):
		for dy in range(-r, r + 1, 2):
			for dx in range(-r, r + 1, 2):
				if absi(dx) == r or absi(dy) == r:
					var c := s.grid.size / 2 + Vector2i(dx, dy)
					if s.check(def, c, 0).is_empty():
						return s.place(def, c, 0)
	return 0


func test_refusal_text_is_for_the_player() -> void:
	check_eq(BuildSession.refusal_text("blocked"), "Can't build there", "blocked")
	check_eq(BuildSession.refusal_text("money"), "Not enough money", "money")
	check_eq(BuildSession.refusal_text(""), "", "no refusal stays empty")


func test_buildings_stand_on_the_lot_ground_with_a_white_apron() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Beach"), "load Beach")
	check(world.start_point().y > 0.5 and is_zero_approx(world.ground_height()),
			"Beach's start point is on the raised road; the lot's ground is at 0")
	var s := BuildSession.new()
	s.setup(import_dir, world)
	s.ledger.money = 100000
	var def := s.catalog.by_unique_name("MathSmall")
	var cell := Vector2i(-1, -1)
	for y in range(0, s.grid.size.y, 4):
		for x in range(0, s.grid.size.x, 4):
			if cell.x < 0 and s.check(def, Vector2i(x, y), 0).is_empty():
				cell = Vector2i(x, y)
	check(cell.x >= 0, "a free spot for a portable")
	var id := s.place(def, cell, 0)
	check(is_equal_approx(s.node_of(id).transform.origin.y, BuildSession.STAND_HEIGHT),
			"it stands just above the lot's ground, not at the road's height")
	var apron := s.apron_cells(def, cell, 0)
	var fp := {}
	for c: Vector2i in s.plan(def, cell, 0)["cells"]:
		fp[c] = true
	check_eq(apron.size(), 46, "the portable's apron is a one-cell ring round its 11 x 14 footprint")
	check(apron.all(func(c: Vector2i) -> bool:
		return [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)].any(func(d: Vector2i) -> bool:
			return not fp.has(c + d))), "every apron cell is on the footprint's edge")
	check_eq(s.ground.get("_aprons").size(), 46, "the ground draws it")
	s.remove(id)
	check(s.ground.get("_aprons").is_empty(), "and drops it with the building")
	s.free()
	world.free()


func test_people_stand_on_a_buildings_walkway_but_not_its_body() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var s := BuildSession.new()
	s.setup(import_dir, world)
	s.ledger.money = 100000
	var def := s.catalog.by_unique_name("MathSmall")
	var c := s.grid.size / 2
	var id := s.place(def, c, 0)
	check(id > 0, "a portable is placed")
	var apron := s.apron_cells(def, c, 0)
	check(not apron.is_empty(), "it has a walkway")
	for cell: Vector2i in apron:
		check(s.walkable(cell), "its walkway is walkable")
		check(s.is_walkway(cell), "and counts as walkway for routes")
	var body := 0
	for cell: Vector2i in s.plan(def, c, 0)["cells"]:
		if not apron.has(cell):
			body += 1
			check(not s.walkable(cell), "its body is not")
	check(body > 0, "it has a body")
	s.remove(id)
	for cell: Vector2i in apron:
		check(s.walkable(cell), "free again once it's gone")
		check(not s.is_walkway(cell), "and no longer a walkway")
	s.free()
	world.free()


func test_placed_buildings_get_their_lightmaps_and_mipmapped_textures() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var node := MeshBuilder.load_glb(BuildingCatalog.glb_path(import_dir,
			BuildingCatalog.load_from(import_dir).by_unique_name("MathSmall").mesh_exterior))
	check(node != null, "the Math portable loads")
	var lit := 0
	var mipmapped := 0
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		for s in mesh.get_surface_count():
			var m := mesh.surface_get_material(s) as BaseMaterial3D
			if m.detail_enabled and m.detail_albedo != null and m.detail_uv_layer == BaseMaterial3D.DETAIL_UV_2:
				lit += 1
			if m.albedo_texture != null and m.albedo_texture.get_image().has_mipmaps():
				mipmapped += 1
	check(lit > 0, "its baked lightmaps are back on (UV2, multiplied): %d surfaces" % lit)
	check(mipmapped > 0, "its textures have mipmaps: %d surfaces" % mipmapped)
	var lods := node.find_children("*LOD1*", "Node3D", true, false)
	check(not lods.is_empty(), "the model carries a low-detail copy")
	for lod in lods:
		check(not (lod as Node3D).visible, "%s is hidden: drawn too, it z-fought and cast doubled shadows" % lod.name)
	node.free()
